#!/usr/bin/env node
"use strict";

const Voice = require("../Voice.js");
const Compose = require("../Compose.js");

const failures = [];
function assert(cond, msg) {
  if (!cond) failures.push(msg);
}

const today = "2026-12-26";

assert(Voice.rewriteVoiceCompose("tea break tomorrow", today) === "tea break tomorrow", "plain dictation stays plain");
assert(Voice.rewriteVoiceCompose("add tea break", today) === "tea break", "add strips the mark");
assert(Voice.rewriteVoiceCompose("add title Tea break", today) === "/title Tea break", "spoken title");
assert(Voice.rewriteVoiceCompose("Add a title Tea break", today) === "/title Tea break", "a title");
assert(Voice.rewriteVoiceCompose("add date tomorrow", today) === "/from tomorrow", "spoken date");
assert(Voice.rewriteVoiceCompose("add from friday", today) === "/from 2027-01-01", "spoken friday");
assert(
  Voice.rewriteVoiceCompose("add title Tea break date tomorrow", today) === "/from tomorrow\n/title Tea break",
  "title and date stack",
);
assert(
  Voice.rewriteVoiceCompose("add tea break from next friday", today) === "tea break\n/from 2027-01-01",
  "note plus next friday",
);
assert(Voice.normalizeVoiceDate("December 28th", today) === "2026-12-28", "month name date");
assert(Voice.normalizeVoiceDate("утре", today, "bg") === "tomorrow", "bulgarian tomorrow");
assert(
  Voice.rewriteVoiceCompose("добави заглавие Чай дата утре", today, "bg") === "/from tomorrow\n/title Чай",
  "bulgarian rewrite",
);
assert(Voice.speechLangOption("bg").code === "BG", "bulgarian code");
assert(Voice.voiceHelpDateWord("bg", "tomorrow") === "утре", "bulgarian tomorrow help");
assert(Voice.voiceHelpDateWord("bg", "friday") === "петък", "bulgarian friday help");
assert(Voice.isSpeechLangId("zz") === false, "unknown language rejected");
assert(Voice.speechLangOptions().length === 15, "site language list");
assert(Voice.speechLangChoices(["bg", "en", "zz"]).map(function(o) { return o.id }).join(",") === "bg,en", "menu lists selected languages only");
assert(Voice.normalizeSpeechLangPref({ selected: ["bg"], active: "en" }).active === "bg", "active language stays in the selected list");
assert(Voice.normalizeSpeechLangPref({}).selected.join(",") === "en", "missing profile languages default to english");

const rewrittenBg = Voice.rewriteVoiceCompose("добави заглавие Чай от петък", today, "bg");
assert(rewrittenBg === "/from 2027-01-01\n/title Чай", "bulgarian from becomes slash date");
const parsedBg = Compose.parseComposeCommands(rewrittenBg, today);
assert(parsedBg.title === "Чай", "desk parser reads rewritten bulgarian title");
assert(parsedBg.forDate === "2027-01-01", "desk parser reads rewritten bulgarian date");

const rewrittenDe = Voice.rewriteVoiceCompose("neu Titel Tee Datum morgen", today, "de");
assert(rewrittenDe.indexOf("/title") === 0 || rewrittenDe.indexOf("/from") !== -1, "german rewrite uses slash commands");
const parsedDe = Compose.parseComposeCommands(rewrittenDe, today);
assert(parsedDe.title === "Tee", "desk parser reads rewritten german title");
assert(parsedDe.forDate === "tomorrow" || parsedDe.forDate === Compose.shiftDateKey(today, 1), "desk parser reads rewritten german date");

const markup = Voice.rewriteVoiceCompose('add title <img src="https://example.invalid/x">', today);
assert(markup.indexOf("<img") !== -1, "rewrite keeps markup as literal text");

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("voice.test.js ok");
