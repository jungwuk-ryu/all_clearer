"use strict";

const assert = require("node:assert/strict");
const http = require("node:http");
const { test } = require("node:test");

const { Clock } = require("../lib/clock");
const { RelayError } = require("../lib/error");
const { measure } = require("../lib/measure");
const { DateProber, tcpRtt } = require("../lib/prober");

/** 씨앗이 같으면 늘 같은 난수. */
function mulberry(seed) {
  let a = seed + 0x6d2b79f5;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** 시간이 저절로 흐르지 않는 가상의 세상. 서버는 1초 단위 Date만 알려 줍니다. */
function world({ seed, aheadUs = 0, lagUs = 0, frozen = false }) {
  const random = mulberry(seed);
  const jitter = () =>
    Math.round(-Math.log(1 - random()) * 2500) +
    (random() < 0.06 ? Math.floor(random() * 180000) : 0);
  const clock = {
    us: Math.floor(random() * 1e9),
    wallOffset: 1790000000000000 + Math.floor(random() * 1e9),
    now: () => clock.us,
  };
  const server = { requests: 0, connections: 0 };
  let first = null;
  const connect = () => {
    server.connections++;
    return {
      prepare: async () => {
        clock.us += 300;
      },
      send: async (at) => {
        server.requests++;
        clock.us = Math.max(clock.us, at) + Math.floor(random() * 1500);
        const sent = clock.us;
        clock.us += 9000 + jitter() + 1500;
        const lag = Math.floor(random() * lagUs);
        let date = Math.floor((clock.us + clock.wallOffset + aheadUs - lag) / 1e6) * 1e6;
        if (frozen) date = first ??= date;
        clock.us += 8000 + jitter();
        return { sent, received: clock.us, date };
      },
    };
  };
  return { clock, connect, server, networkRtt: 17500 };
}

const at = (values, q) => [...values].sort((a, b) => a - b)[Math.round((values.length - 1) * q)];

test("표준시와 맞는 서버는 적은 요청으로 확인한다", async () => {
  const errors = [];
  const requests = [];
  for (let seed = 0; seed < 60; seed++) {
    const site = world({ seed });
    const { readings, agreement, steps } = await measure(site);
    assert.equal(readings.length, 1);
    assert.ok(agreement > 0.7);
    assert.ok(steps.length >= 4);
    errors.push(Math.abs(readings[0].offsetMs));
    requests.push(site.server.requests);
  }
  assert.ok(at(errors, 0.95) < 10, `p95 ${at(errors, 0.95)}ms`);
  assert.ok(at(requests, 0.5) <= 7, `요청 ${at(requests, 0.5)}번`);
});

test("어긋난 서버는 연결을 바꿔 가며 세 번 잰다", async () => {
  for (const aheadUs of [-700000, 60000, 5000000]) {
    const errors = [];
    for (let seed = 0; seed < 30; seed++) {
      const site = world({ seed, aheadUs });
      const { readings } = await measure(site);
      assert.equal(readings.length, 3);
      assert.equal(site.server.connections, 3);
      errors.push(...readings.map((r) => Math.abs(r.offsetMs - aheadUs / 1000)));
    }
    assert.ok(at(errors, 0.95) < 20, `${aheadUs}: p95 ${at(errors, 0.95)}ms`);
  }
});

test("재는 동안 요청마다 도중 상황을 알린다", async () => {
  const site = world({ seed: 3, aheadUs: 60000 });
  const seen = [];
  await measure(site, (progress) => seen.push(progress));
  assert.equal(seen.length, site.server.requests);
  assert.deepEqual(seen.map((p) => p.requests), seen.map((_, i) => i + 1));
  for (let i = 1; i < seen.length; i++) assert.ok(seen[i].errorMs <= seen[i - 1].errorMs);
  assert.ok(seen[0].rttMs > 10);
});

test("도중에 그만두어도 쓸 수 있도록 거기까지의 결과를 함께 보낸다", async () => {
  const site = world({ seed: 3, aheadUs: 2310000 });
  const seen = [];
  const { readings } = await measure(site, (progress) => seen.push(progress.readings));
  // 첫 연결로 재는 동안에는 점점 또렷해지고, 확인하는 동안에는 다 잰 것만 담깁니다.
  const first = readings[0].samples;
  const width = seen.map(([r]) => r.bracketMs);
  assert.ok(width[0] > 900 && width[first - 1] < 60);
  assert.deepEqual(seen[first - 1], [readings[0]]);
  for (const partial of seen.slice(first)) assert.deepEqual(partial[0], readings[0]);
  assert.ok(Math.abs(seen[first - 1][0].offsetMs - 2310) < 20);
});

test("멈춰 있는 Date는 시계로 쓰지 않는다", async () => {
  await assert.rejects(measure(world({ seed: 1, frozen: true })), { reason: "staleDate" });
});

test("실패를 되풀이하면 이유를 알린다", async () => {
  const site = world({ seed: 1 });
  let tried = 0;
  const connect = () => ({
    prepare: async () => {},
    send: async () => {
      tried++;
      throw new RelayError("timeout");
    },
  });
  await assert.rejects(measure({ ...site, connect }), { reason: "timeout" });
  assert.equal(tried, 6);
});

test("실제 연결로 3초 빠른 서버를 찾아낸다", { timeout: 30000 }, async () => {
  const ahead = 3210;
  const server = http.createServer((request, response) => {
    assert.equal(request.method, "HEAD");
    response.sendDate = false;
    response.setHeader("Date", new Date(Date.now() + ahead).toUTCString());
    // 옮겨 가라는 응답이어도 시각만 읽고 따라가지 않습니다.
    response.writeHead(302, { Location: "http://127.0.0.1:1/" }).end();
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  try {
    const clock = new Clock();
    const { port } = server.address();
    const target = { secure: false, host: "example.com", port };
    const networkRtt = await tcpRtt("127.0.0.1", port, clock);
    assert.ok(networkRtt > 0 && networkRtt < 50000);
    const { readings } = await measure({
      clock,
      networkRtt,
      connect: (path) => new DateProber(target, "127.0.0.1", path, clock),
    });
    for (const { offsetMs } of readings) {
      assert.ok(Math.abs(offsetMs - ahead) < 15, `${offsetMs}ms`);
    }
  } finally {
    server.close();
  }
});

test("Date가 없는 서버", { timeout: 30000 }, async () => {
  const paths = [];
  const server = http.createServer((request, response) => {
    paths.push(request.url.split("?")[0]);
    response.sendDate = false;
    response.end();
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  try {
    const clock = new Clock();
    const target = { secure: false, host: "example.com", port: server.address().port };
    await assert.rejects(
      measure({
        clock,
        networkRtt: null,
        connect: (path) => new DateProber(target, "127.0.0.1", path, clock),
      }),
      { reason: "noDate" },
    );
    assert.deepEqual(paths, ["/favicon.ico", "/"]);
  } finally {
    server.close();
  }
});
