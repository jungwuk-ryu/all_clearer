"use strict";

const http = require("node:http");
const https = require("node:https");
const net = require("node:net");

const { RelayError } = require("./error");

const TIMEOUT_MS = 4000;

const failure = (error) => {
  if (error instanceof RelayError) return error;
  const unreachable = ["ECONNREFUSED", "EHOSTUNREACH", "ENETUNREACH"];
  return new RelayError(
    unreachable.includes(error?.code) ? "offline" : "other",
    error?.code ?? error?.message,
  );
};

/**
 * 연결 하나로 HEAD 요청을 하나씩 보내 `Date`를 읽습니다.
 *
 * 상태 코드는 따지지 않습니다. 302든 403이든 `Date`만 있으면 시계로 충분하므로
 * 다른 주소로 옮겨 가라는 응답도 따라가지 않습니다.
 */
class DateProber {
  constructor(target, address, path, clock) {
    const { request, Agent } = target.secure ? https : http;
    this.clock = clock;
    this.request = request;
    this.agent = new Agent({ keepAlive: true, maxSockets: 1 });
    this.options = {
      method: "HEAD",
      host: address,
      port: target.port,
      servername: target.host,
      agent: this.agent,
      headers: {
        Host: target.host,
        "User-Agent": "AllClearer/2 (clock check)",
        Accept: "*/*",
        "Cache-Control": "no-cache",
      },
    };
    this.path = path;
    this.next = null;
  }

  /** 연결까지 마쳐 두고, 보내기만 하면 되는 상태로 둡니다. */
  async prepare() {
    if (this.next) return;
    const request = this.request({
      ...this.options,
      path: `${this.path}?_=${Math.random().toString(36).slice(2)}`,
    });
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        request.destroy();
        reject(new RelayError("timeout"));
      }, TIMEOUT_MS);
      const done = (settle) => (value) => {
        clearTimeout(timer);
        settle(value);
      };
      request.on("error", done((error) => reject(failure(error))));
      request.once("socket", (socket) => {
        if (socket.connecting || socket.secureConnecting) {
          socket.once(
            this.request === https.request ? "secureConnect" : "connect",
            done(resolve),
          );
        } else {
          done(resolve)();
        }
      });
    });
    this.next = request;
  }

  async send(at) {
    await this.prepare();
    const request = this.next;
    this.next = null;
    await this.clock.until(at);
    // 기다리는 사이에 서버가 연결을 끊었을 수 있습니다.
    if (request.destroyed) throw new RelayError("other", "closed");
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        request.destroy();
        reject(new RelayError("timeout"));
      }, TIMEOUT_MS);
      request.once("error", (error) => {
        clearTimeout(timer);
        reject(failure(error));
      });
      request.once("response", (response) => {
        const received = this.clock.now();
        clearTimeout(timer);
        response.on("error", () => {});
        response.resume();
        const text = response.headers.date;
        const date = Date.parse(text ?? "") * 1000;
        if (!Number.isFinite(date)) return reject(new RelayError("noDate"));
        if (Number(response.headers.age) > 0) {
          return reject(new RelayError("staleDate"));
        }
        resolve({ sent, received, date, text });
      });
      const sent = this.clock.now();
      request.end();
    });
  }

  close() {
    this.next?.destroy();
    this.next = null;
    this.agent.destroy();
  }
}

/** TCP 연결에 걸리는 시간으로 순수한 네트워크 왕복을 잽니다. */
async function tcpRtt(address, port, clock, samples = 2) {
  let best = null;
  for (let i = 0; i < samples; i++) {
    const start = clock.now();
    const socket = net.connect({ host: address, port });
    const elapsed = await new Promise((resolve) => {
      socket.setTimeout(2000, () => resolve(null));
      socket.once("error", () => resolve(null));
      socket.once("connect", () => resolve(clock.now() - start));
    });
    socket.destroy();
    if (elapsed === null) return best;
    if (best === null || elapsed < best) best = elapsed;
  }
  return best;
}

module.exports = { DateProber, tcpRtt };
