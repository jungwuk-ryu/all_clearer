"use strict";

const { onRequest } = require("firebase-functions/v2/https");
const logger = require("firebase-functions/logger");

const { Relay } = require("./lib/relay");

const relay = new Relay({ log: logger });

exports.getServerTime = onRequest(
  { region: "asia-northeast3", cors: true },
  (request, response) => relay.reply(request.query, response),
);
