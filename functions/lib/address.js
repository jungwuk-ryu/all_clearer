"use strict";

const dns = require("node:dns/promises");
const net = require("node:net");

const { RelayError } = require("./error");

/**
 * 이 함수는 아무나 부를 수 있고, 받은 주소로 직접 접속합니다. 구글 내부망이나 자기
 * 자신을 두드리는 데 쓰이지 않도록 공개된 인터넷 주소만 허용합니다.
 */
const blocked = new net.BlockList();
for (const [address, prefix] of [
  ["0.0.0.0", 8], ["10.0.0.0", 8], ["100.64.0.0", 10], ["127.0.0.0", 8],
  ["169.254.0.0", 16], ["172.16.0.0", 12], ["192.0.0.0", 24],
  ["192.0.2.0", 24], ["192.88.99.0", 24], ["192.168.0.0", 16],
  ["198.18.0.0", 15], ["198.51.100.0", 24], ["203.0.113.0", 24],
  ["224.0.0.0", 4], ["240.0.0.0", 4],
]) {
  blocked.addSubnet(address, prefix, "ipv4");
}

// 배정된 공개 주소(2000::/3) 가운데에서도 다른 주소를 품거나 시험용인 것.
const publicV6 = new net.BlockList();
publicV6.addSubnet("2000::", 3, "ipv6");
for (const [address, prefix] of [
  ["2001::", 23], ["2001:db8::", 32], ["2002::", 16], ["3fff::", 20],
]) {
  blocked.addSubnet(address, prefix, "ipv6");
}

function isPublic(address) {
  switch (net.isIP(address)) {
    case 4:
      return !blocked.check(address, "ipv4");
    case 6:
      return publicV6.check(address, "ipv6") && !blocked.check(address, "ipv6");
    default:
      return false;
  }
}

/** 받은 주소에서 측정에 필요한 부분만 골라냅니다. */
function parseTarget(text) {
  let url;
  try {
    url = new URL(text);
  } catch {
    throw new RelayError("badUrl");
  }
  const secure = url.protocol === "https:";
  const host = url.hostname.toLowerCase().replace(/\.$/, "");
  const port = Number(url.port || (secure ? 443 : 80));
  if (
    (!secure && url.protocol !== "http:") ||
    url.username || url.password ||
    (port !== 80 && port !== 443) ||
    host.length > 253 ||
    !/^[a-z0-9_-]+(\.[a-z0-9_-]+)+$/.test(host) ||
    net.isIP(host) ||
    /\.(internal|local|localhost|home|lan|arpa)$/.test(host)
  ) {
    throw new RelayError("badUrl");
  }
  return { secure, host, port, key: `${secure ? "https" : "http"}://${host}:${port}` };
}

/**
 * 이름을 주소로 바꿉니다. 확인한 주소와 실제로 접속하는 주소가 달라지지 않도록,
 * 접속할 때는 이름을 다시 묻지 않고 여기서 고른 주소를 씁니다.
 */
async function resolvePublic(host) {
  let found;
  try {
    found = await dns.lookup(host, { all: true, order: "ipv4first" });
  } catch {
    throw new RelayError("offline");
  }
  // 하나라도 내부 주소가 섞여 있으면 정상적인 예매처가 아닙니다.
  if (!found.length || !found.every(({ address }) => isPublic(address))) {
    throw new RelayError("badUrl");
  }
  return found[0].address;
}

module.exports = { isPublic, parseTarget, resolvePublic };
