"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");

const { RelayError } = require("../lib/error");
const { Relay } = require("../lib/relay");

const ask = { url: "https://ticket.example.com/", v: "2" };

/** 실제로 재지 않고 몇 번 불렸는지만 셉니다. */
function fake(options = {}) {
  const clock = { us: 1000000, now: () => clock.us, wallMs: () => clock.us / 1000 };
  const relay = new Relay({ clock, log: { error() {} }, ...options });
  const waiting = [];
  relay.measured = [];
  relay.measure = (target, notify) => {
    relay.measured.push(target.host);
    return new Promise((resolve, reject) => waiting.push({ resolve, reject, notify }));
  };
  return { relay, clock, waiting };
}

test("이 함수의 시각을 알려 준다", async () => {
  const before = Date.now();
  const { status, body } = await new Relay().answer({ ping: "1", v: "2" });
  assert.equal(status, 200);
  assert.ok(body.receivedAt >= before && body.sentAt >= body.receivedAt);
  assert.ok(body.sentAt <= Date.now() + 1);
});

test("동시에 물어도 예매처에는 한 번만 묻는다", async () => {
  const { relay, clock, waiting } = fake();
  const asked = [relay.answer(ask), relay.answer(ask), relay.answer({ ...ask, url: `${ask.url}?a=1` })];
  await Promise.resolve();
  assert.equal(relay.measured.length, 1);
  waiting[0].resolve({ readings: [1] });
  for (const { status, body } of await Promise.all(asked)) {
    assert.equal(status, 200);
    assert.deepEqual(body, { readings: [1] });
  }

  clock.us += 19000000;
  await relay.answer(ask);
  assert.equal(relay.measured.length, 1);
  clock.us += 2000000;
  const later = relay.answer(ask);
  assert.equal(relay.measured.length, 2);
  waiting[1].resolve({});
  await later;
});

test("도중 상황과 결과를 한 줄씩 흘려보낸다", async () => {
  const { relay, waiting } = fake();
  const open = () => {
    const response = {
      headers: {}, lines: [], headersSent: false, statusCode: 0,
      setHeader: (name, value) => (response.headers[name] = value),
      write: (text) => {
        response.headersSent = true;
        response.lines.push(JSON.parse(text));
      },
      end: () => (response.ended = true),
    };
    return response;
  };
  const first = open();
  const late = open();
  const gone = open();
  const replies = [relay.reply(ask, first), relay.reply(ask, gone)];
  waiting[0].notify({ requests: 1 });
  gone.destroyed = true;
  replies.push(relay.reply(ask, late));
  waiting[0].notify({ requests: 2 });
  waiting[0].resolve({ readings: [] });
  await Promise.all(replies);
  assert.deepEqual(first.lines, [{ requests: 1 }, { requests: 2 }, { readings: [] }]);
  assert.deepEqual(late.lines, [{ requests: 2 }, { readings: [] }]);
  assert.deepEqual(gone.lines, [{ requests: 1 }]);
  assert.equal(first.statusCode, 200);
  assert.ok(first.ended && late.ended);

  const bad = open();
  await relay.reply({ v: "2" }, bad);
  assert.equal(bad.statusCode, 400);
  assert.deepEqual(bad.lines, [{ error: "badUrl" }]);
});

test("실패는 3초만 기억한다", async () => {
  const { relay, clock, waiting } = fake();
  const asked = relay.answer(ask);
  waiting[0].reject(new RelayError("noDate"));
  assert.deepEqual(await asked, { status: 404, body: { error: "noDate" } });
  clock.us += 2000000;
  assert.equal((await relay.answer(ask)).status, 404);
  assert.equal(relay.measured.length, 1);
  clock.us += 2000000;
  relay.answer(ask);
  assert.equal(relay.measured.length, 2);
});

test("한꺼번에 너무 많은 곳을 재지 않는다", async () => {
  const { relay, waiting } = fake({ maxRunning: 2 });
  const first = relay.answer({ ...ask, url: "https://a.example.com" });
  relay.answer({ ...ask, url: "https://b.example.com" });
  assert.equal((await relay.answer({ ...ask, url: "https://c.example.com" })).status, 503);
  waiting[0].resolve({});
  await first;
  relay.answer({ ...ask, url: "https://c.example.com" });
  assert.deepEqual(relay.measured, ["a.example.com", "b.example.com", "c.example.com"]);
});

test("1.x 형식으로 물어도 한꺼번에 재는 수에 함께 친다", async () => {
  const looking = [];
  const relay = new Relay({
    maxRunning: 2,
    log: { error() {} },
    resolve: () => new Promise((_, reject) => looking.push(reject)),
  });
  const old = { url: "https://ticket.example.com/" };
  const asked = [relay.answer(old), relay.answer(old)];
  assert.equal((await relay.answer(old)).status, 503);
  assert.equal((await relay.answer(ask)).status, 503);
  assert.equal(looking.length, 2);

  for (const reject of looking) reject(new RelayError("offline"));
  await Promise.all(asked);
  assert.equal(relay.running, 0);
  relay.answer(old);
  assert.equal(looking.length, 3);
});

test("내부 주소와 뜻밖의 오류는 자세히 알려 주지 않는다", async () => {
  const { relay, waiting } = fake();
  assert.equal((await relay.answer({ v: "2" })).status, 400);
  assert.equal((await relay.answer({ url: "http://169.254.169.254/", v: "2" })).status, 400);
  const asked = relay.answer(ask);
  waiting[0].reject(new Error("secret"));
  assert.deepEqual(await asked, { status: 502, body: { error: "other" } });
});
