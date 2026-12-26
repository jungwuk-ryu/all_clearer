"use strict";

/**
 * 뒤로 가지 않는 시계(µs)와, 그 위에서 읽는 이 컴퓨터의 시각.
 *
 * `Date.now()`는 1ms 단위라 값이 바뀌는 순간을 잡아 두 시계의 차이를 구합니다. 구글
 * 서버의 시각은 구글이 관리하는 표준시입니다.
 */
class Clock {
  constructor() {
    this.offset = null;
    this.readAt = 0;
  }

  now() {
    return Number(process.hrtime.bigint() / 1000n);
  }

  /** 표준시 − 단조 시계(µs). */
  get wallOffset() {
    const now = this.now();
    if (this.offset === null || now - this.readAt > 5000000) {
      const before = Date.now();
      let after = before;
      while (after === before) after = Date.now();
      this.readAt = this.now();
      this.offset = after * 1000 - this.readAt;
    }
    return this.offset;
  }

  /** 표준시(ms, 소수점 아래까지). */
  wallMs() {
    const offset = this.wallOffset;
    return (this.now() + offset) / 1000;
  }

  /** [at]까지 기다립니다. 다른 측정을 막지 않도록 바쁘게 돌지 않습니다. */
  async until(at) {
    const wait = (at - this.now()) / 1000;
    if (wait > 0) await new Promise((done) => setTimeout(done, wait));
  }
}

module.exports = { Clock };
