"use strict";

/**
 * Firebase 없이 중계 함수만 켭니다. 웹 앱을 컴퓨터에서 돌려 볼 때 씁니다.
 *
 *     npm run local   →  http://localhost:8787/getServerTime
 */
const http = require("node:http");

const { Relay } = require("./lib/relay");

const relay = new Relay();
const port = Number(process.env.PORT ?? 8787);

http
  .createServer((request, response) => {
    const url = new URL(request.url, "http://localhost");
    response.setHeader("Access-Control-Allow-Origin", "*");
    relay.reply(Object.fromEntries(url.searchParams), response);
  })
  .listen(port, "localhost", () => {
    console.log(`http://localhost:${port}/getServerTime`);
  });
