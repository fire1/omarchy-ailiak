#!/usr/bin/env node
"use strict";

const { spawnSync } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const helper = path.join(__dirname, "..", "bin", "ailiak-voice");
const failures = [];

function assert(cond, msg) {
  if (!cond) failures.push(msg);
}

function run(args, env) {
  return spawnSync(helper, args, {
    encoding: "utf8",
    env: { ...process.env, ...env },
  });
}

const home = fs.mkdtempSync(path.join(os.tmpdir(), "ailiak-voice-"));
const env = { HOME: home };

const bad = run(["lang", "zz"], env);
assert(bad.status !== 0, "unknown language should fail");
const badJson = JSON.parse(bad.stdout || "{}");
assert(badJson.ok === false, "unknown language returns ok:false");

const saved = run(["lang", "bg"], env);
assert(saved.status === 0, "saving bulgarian should succeed");
const savedJson = JSON.parse(saved.stdout || "{}");
assert(savedJson.lang === "bg", "saved language is bulgarian");

const loaded = run(["lang"], env);
const loadedJson = JSON.parse(loaded.stdout || "{}");
assert(loadedJson.ok === true && loadedJson.lang === "bg", "saved language is read back");

const langFile = path.join(home, ".config", "ailiak", "omarchy-plugin-lang");
assert(fs.existsSync(langFile), "language file is written");
assert((fs.statSync(langFile).mode & 0o777) === 0o600, "language file is private");

const startBad = run(["start", "zz"], env);
assert(startBad.status !== 0, "start with unknown language should fail");

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("voice-helper.test.js ok");
