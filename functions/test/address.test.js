"use strict";

const assert = require("node:assert/strict");
const { test } = require("node:test");

const { isPublic, parseTarget } = require("../lib/address");

test("내부망과 특수 주소에는 접속하지 않는다", () => {
  for (const address of [
    "0.0.0.0", "10.1.2.3", "100.100.0.1", "127.0.0.1", "169.254.169.254",
    "172.20.0.1", "192.168.0.1", "198.18.0.1", "224.0.0.1", "255.255.255.255",
    "::", "::1", "::ffff:10.0.0.1", "::ffff:8.8.8.8", "64:ff9b::a00:1",
    "2001:db8::1", "2001::1", "2002:a00:1::", "fd00::1", "fe80::1", "ff02::1",
    "", "example.com",
  ]) {
    assert.equal(isPublic(address), false, address);
  }
  for (const address of ["8.8.8.8", "211.233.80.1", "2404:6800:4004:800::200e"]) {
    assert.equal(isPublic(address), true, address);
  }
});

test("측정할 수 있는 주소만 받는다", () => {
  const { secure, host, port } = parseTarget("https://Ticket.Melon.com/a?b=1#c");
  assert.deepEqual({ secure, host, port }, { secure: true, host: "ticket.melon.com", port: 443 });
  assert.equal(parseTarget("http://example.com").port, 80);
  // 한글 주소는 퓨니코드로 바뀝니다.
  assert.match(parseTarget("https://한글.kr").host, /^xn--/);

  for (const url of [
    undefined, "", "example.com", "ftp://example.com", "file:///etc/passwd",
    "https://localhost", "https://127.0.0.1", "https://2130706433", "https://0x7f.1",
    "https://[::1]", "https://example.com:8080", "https://user:pw@example.com",
    "http://metadata.google.internal", "http://metadata.google.internal.",
    "https://printer.local",
  ]) {
    assert.throws(() => parseTarget(url), { reason: "badUrl" }, String(url));
  }
});
