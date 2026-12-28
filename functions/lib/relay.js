"use strict";

const { parseTarget, resolvePublic } = require("./address");
const { Clock } = require("./clock");
const { RelayError } = require("./error");
const { measure } = require("./measure");
const { DateProber, tcpRtt } = require("./prober");

/**
 * 웹 브라우저를 대신해 예매처의 시각을 재 주는 중계.
 *
 * 브라우저는 다른 사이트의 `Date` 헤더를 읽을 수 없습니다(CORS). 여기서 재고, 앱은
 * 이 함수의 시계에 자신을 맞춥니다.
 *
 * - `?ping=1&v=2` → `{receivedAt, sentAt}` 이 함수의 시각(ms)
 * - `?url=…&v=2` → `{readings: [{offsetMs, errorMs, maxErrorMs, bracketMs, samples}], agreement, steps}`
 *   재는 동안 `{requests, errorMs, rttMs, readings?}`를 한 줄씩 먼저 보냅니다.
 * - `?url=…` → `{serverTime}` 1.x 웹 앱이 쓰던 형식
 *
 * 실패하면 `{error}`에 이유를 담습니다.
 */
class Relay {
  constructor({
    clock = new Clock(),
    resolve = resolvePublic,
    log = console,
    keepMs = 20000,
    maxRunning = 12,
  } = {}) {
    this.clock = clock;
    this.resolve = resolve;
    this.log = log;
    this.keep = keepMs * 1000;
    this.maxRunning = maxRunning;
    this.running = 0;
    this.known = new Map();
  }

  /** 요청 하나에 답합니다. 재는 데 몇 초가 걸리므로 도중 상황을 줄 단위로 흘려보냅니다. */
  async reply(query, response) {
    response.setHeader("Cache-Control", "no-store");
    const line = (status, body) => {
      if (response.destroyed) return;
      if (!response.headersSent) {
        response.statusCode = status;
        response.setHeader("Content-Type", "application/x-ndjson; charset=utf-8");
      }
      response.write(`${JSON.stringify(body)}\n`);
    };
    const { status, body } = await this.answer(query, (progress) => line(200, progress));
    line(status, body);
    response.end();
  }

  async answer(query, onProgress = () => {}) {
    const receivedAt = this.clock.wallMs();
    try {
      if (query.ping) {
        return { status: 200, body: { receivedAt, sentAt: this.clock.wallMs() } };
      }
      const target = parseTarget(query.url);
      const body =
        query.v === "2"
          ? await this.shared(`2 ${target.key}`, (notify) => this.measure(target, notify), onProgress)
          : await this.readOnce(target);
      return { status: 200, body };
    } catch (error) {
      if (!(error instanceof RelayError)) this.log.error(error);
      const known = error instanceof RelayError ? error : new RelayError("other");
      return { status: known.status, body: { error: known.reason } };
    }
  }

  /**
   * 오픈 직전에는 많은 사람이 같은 예매처를 묻습니다. 재는 중이면 함께 기다리고,
   * 방금 쟀으면 그 값을 나눠 써서 예매처에는 한 번만 묻습니다.
   */
  shared(key, work, onProgress) {
    const now = this.clock.now();
    const known = this.known.get(key);
    if (known && now < known.until) {
      known.watchers.push(onProgress);
      return known.result;
    }
    this.begin();
    const entry = { until: Infinity, result: null, watchers: [onProgress] };
    const settle = (kept) => {
      this.running--;
      entry.until = this.clock.now() + kept;
    };
    entry.result = work((progress) => entry.watchers.forEach((watch) => watch(progress)));
    entry.result.then(
      () => settle(this.keep),
      () => settle(Math.min(this.keep, 3000000)),
    );
    for (const [other, { until }] of this.known) {
      if (until < now) this.known.delete(other);
    }
    this.known.set(key, entry);
    return entry.result;
  }

  /** 한꺼번에 재는 수를 묶어 둡니다. 끝나면 `running`을 되돌려야 합니다. */
  begin() {
    if (this.running >= this.maxRunning) throw new RelayError("busy");
    this.running++;
  }

  async measure(target, onProgress) {
    const address = await this.resolve(target.host);
    const site = {
      clock: this.clock,
      networkRtt: await tcpRtt(address, target.port, this.clock),
      connect: (path) => new DateProber(target, address, path, this.clock),
    };
    return measure(site, onProgress);
  }

  /** 읽은 시각은 금방 낡으므로 나눠 쓰지 않습니다. */
  async readOnce(target) {
    this.begin();
    try {
      const address = await this.resolve(target.host);
      const prober = new DateProber(target, address, "/", this.clock);
      try {
        return { serverTime: (await prober.send(0)).text };
      } finally {
        prober.close();
      }
    } finally {
      this.running--;
    }
  }
}

module.exports = { Relay };
