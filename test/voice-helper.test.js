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

const models = path.join(home, "models");
fs.mkdirSync(models, { recursive: true });
const logFile = path.join(home, "voxtype.log");
const fake = path.join(home, "voxtype");
fs.writeFileSync(fake, `#!/usr/bin/env python3
import os, sys
from pathlib import Path
args = sys.argv[1:]
log = Path(os.environ["FAKE_VOXTYPE_LOG"])
prev = log.read_text(encoding="utf-8") if log.exists() else ""
log.write_text(prev + " ".join(args) + "\\n", encoding="utf-8")
if args[:2] == ["config", "get"]:
    key = args[2] if len(args) > 2 else ""
    print("base.en" if key.endswith("model") else "en")
    raise SystemExit(0)
if args[:1] == ["status"]:
    print("idle")
    raise SystemExit(0)
if args[:1] == ["setup"]:
    models = Path(os.environ["VOXTYPE_MODELS_DIR"])
    models.mkdir(parents=True, exist_ok=True)
    (models / "ggml-base.bin").write_bytes(b"fake-model")
    raise SystemExit(0)
raise SystemExit(0)
`);
fs.chmodSync(fake, 0o755);

const voiceEnv = {
  HOME: home,
  AILIAK_VOXTYPE: fake,
  VOXTYPE_MODELS_DIR: models,
  FAKE_VOXTYPE_LOG: logFile,
};

const readyMissing = run(["ready", "bg"], voiceEnv);
assert(readyMissing.status !== 0, "bulgarian should be unready without a multilingual model");
const readyMissingJson = JSON.parse(readyMissing.stdout || "{}");
assert(readyMissingJson.error === "model", "unready language reports model");

const readyEn = run(["ready", "en"], voiceEnv);
assert(readyEn.status === 0, "english stays ready with the installed model");

const missingBin = run(["install", "bg"], { HOME: home, AILIAK_VOXTYPE: path.join(home, "no-voxtype") });
assert(missingBin.status !== 0, "install without voxtype should fail");
assert(JSON.parse(missingBin.stdout || "{}").error === "missing", "install without voxtype reports missing");

const installed = run(["install", "bg"], voiceEnv);
assert(installed.status === 0, "install should download the multilingual model");
const installedJson = JSON.parse(installed.stdout || "{}");
assert(installedJson.ok === true && installedJson.model === "base", "install reports the base model");
assert(fs.existsSync(path.join(models, "ggml-base.bin")), "install writes the multilingual model");
const setupLog = fs.readFileSync(logFile, "utf8");
assert(setupLog.indexOf("setup --download --model base") !== -1, "install asks voxtype to download base");
assert(setupLog.indexOf("--activate") === -1, "install does not switch the default voxtype model");

const readyAfter = run(["ready", "bg"], voiceEnv);
assert(readyAfter.status === 0, "bulgarian is ready after install");

fs.writeFileSync(logFile, "");
const again = run(["install", "bg"], voiceEnv);
assert(again.status === 0, "install is a no-op when the model is already present");
assert(JSON.parse(again.stdout || "{}").installed === false, "second install does not download again");
assert(fs.readFileSync(logFile, "utf8").indexOf("setup") === -1, "second install skips voxtype setup");

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("voice-helper.test.js ok");
