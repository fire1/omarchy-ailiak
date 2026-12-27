#!/usr/bin/env node
"use strict";

const { spawnSync } = require("child_process");
const path = require("path");

const helper = path.join(__dirname, "..", "bin", "ailiak-mcp");

function run(payload) {
  return spawnSync(helper, [], {
    input: JSON.stringify(payload),
    encoding: "utf8",
  });
}

const failures = [];
function assert(cond, msg) {
  if (!cond) failures.push(msg);
}

const unknown = run({ op: "nope" });
assert(unknown.status !== 0, "unknown op should fail");
const unknownJson = JSON.parse(unknown.stdout || "{}");
assert(unknownJson.ok === false, "unknown op returns ok:false");

const badToken = run({ op: "save-token", token: "not-a-token" });
assert(badToken.status !== 0, "bad token should fail");
const badJson = JSON.parse(badToken.stdout || "{}");
assert(String(badJson.error || "").indexOf("ailiak_") !== -1, "bad token error names the prefix");
assert(String(badToken.stdout).indexOf("not-a-token") === -1, "helper must not echo a rejected token");

const bringEmpty = run({ op: "bring", ids: [], forDate: "2026-12-26" });
assert(bringEmpty.status !== 0, "bring without ids should fail");
const bringEmptyJson = JSON.parse(bringEmpty.stdout || "{}");
assert(bringEmptyJson.ok === false, "bring without ids returns ok:false");

const parkEmpty = run({ op: "park", ids: ["", "  "] });
assert(parkEmpty.status !== 0, "park without usable ids should fail");

const dismissBad = run({ op: "dismiss-notice", day: "today" });
assert(dismissBad.status !== 0, "dismiss-notice needs a day key");

const fs = require("fs");
const os = require("os");
const tmpHome = fs.mkdtempSync(path.join(os.tmpdir(), "ailiak-helper-"));
const isolated = spawnSync(helper, [], {
  input: JSON.stringify({ op: "dismiss-notice", day: "2026-12-26" }),
  encoding: "utf8",
  env: { ...process.env, HOME: tmpHome },
});
assert(isolated.status === 0, "dismiss-notice writes under HOME");
const isolatedJson = JSON.parse(isolated.stdout || "{}");
assert(isolatedJson.ok === true && isolatedJson.noticeDismissedDay === "2026-12-26", "dismiss-notice returns the day");
const status = spawnSync(helper, [], {
  input: JSON.stringify({ op: "status" }),
  encoding: "utf8",
  env: { ...process.env, HOME: tmpHome },
});
const statusJson = JSON.parse(status.stdout || "{}");
assert(statusJson.ok === true && statusJson.hasToken === false, "isolated status has no token");
assert(statusJson.noticeDismissedDay === "2026-12-26", "status returns the dismissed day");
assert(String(status.stdout).indexOf("ailiak_") === -1, "status must not print a token");

const cacheDir = path.join(tmpHome, ".config", "ailiak");
fs.mkdirSync(cacheDir, { recursive: true });
fs.writeFileSync(path.join(cacheDir, "omarchy-plugin-settings"), JSON.stringify({
  speech: { selected: ["bg", "en", "zz"], active: "bg" },
}) + "\n");
const cached = spawnSync(helper, [], {
  input: JSON.stringify({ op: "settings-cache" }),
  encoding: "utf8",
  env: { ...process.env, HOME: tmpHome },
});
const cachedJson = JSON.parse(cached.stdout || "{}");
assert(cachedJson.ok === true, "settings-cache succeeds");
assert(cachedJson.speech.selected.join(",") === "bg,en", "cache keeps selected profile languages");
assert(cachedJson.speech.active === "bg", "cache keeps the active language");
assert(String(cached.stdout).indexOf("zz") === -1, "cache drops unknown languages");
fs.rmSync(tmpHome, { recursive: true, force: true });

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("helper.test.js ok");
