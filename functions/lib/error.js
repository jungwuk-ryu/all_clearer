"use strict";

/** 앱에 알려 줄 실패 이유와 HTTP 상태 코드. */
const STATUS = {
  badUrl: 400,
  noDate: 404,
  staleDate: 409,
  busy: 503,
  offline: 502,
  other: 502,
  timeout: 504,
};

class RelayError extends Error {
  constructor(reason, detail) {
    super(detail ? `${reason}: ${detail}` : reason);
    this.reason = reason;
  }

  get status() {
    return STATUS[this.reason];
  }
}

module.exports = { RelayError };
