#!/usr/bin/env node
"use strict";

const Compose = require("../Compose.js");

const failures = [];

function assert(cond, msg) {
  if (!cond) failures.push(msg);
}

const today = "2026-12-26";

const a = Compose.parseComposeCommands("/title Hello\n/estimate 1h 30m body", today);
assert(a.title === "Hello", `title expected Hello, got ${JSON.stringify(a.title)}`);
assert(a.estimateSeconds === 5400, `estimate expected 5400, got ${a.estimateSeconds}`);
assert(a.text === "body", `text expected body, got ${JSON.stringify(a.text)}`);

const b = Compose.parseComposeCommands("/details line1\nline2\n/not-a-cmd", today);
assert(
  b.detail.includes("line1") && b.detail.includes("line2") && b.detail.includes("/not-a-cmd"),
  `details should keep newlines and unknown slash text: ${JSON.stringify(b.detail)}`,
);

const help = Compose.parseComposeCommands("/help short note\n/estimate 1h body", today);
assert(help.detail === "short note", `/help should fill details: ${JSON.stringify(help.detail)}`);
assert(help.estimateSeconds === 3600, `/help must not claim EOF; est=${help.estimateSeconds}`);
assert(help.text === "body", `/help leftover body: ${JSON.stringify(help.text)}`);

const d = Compose.parseComposeCommands("/estimate 1h leftover words /done", today);
assert(d.estimateSeconds === 3600, `est 1h → 3600, got ${d.estimateSeconds}`);
assert(d.done === true, "done flag should be set");
assert(d.text.includes("leftover"), `leftover should be body, got ${JSON.stringify(d.text)}`);

assert(Compose.parseDurationToSeconds("1h 30m") === 5400, "duration 1h 30m");
assert(Compose.parseForDateArg("12-17", "2026-03-01") === "2026-12-17", "MM-DD should use current year");
assert(Compose.parseForDateArg("26-12-17", "2026-03-01") === "2026-12-17", "yy-mm-dd should expand century");
assert(Compose.parseForDateArg("02-31", "2026-01-01") === null, "invalid MM-DD should be null");

const todo = Compose.parseComposeCommands("ship it /todo", today);
assert(todo.forDate === "2026-12-27", `/todo should be tomorrow, got ${todo.forDate}`);
assert(todo.text === "ship it", `/todo body: ${JSON.stringify(todo.text)}`);

const from = Compose.parseComposeCommands("call /from tomorrow", today);
assert(from.forDate === "2026-12-27", `/from tomorrow: ${from.forDate}`);

const plain = Compose.parseComposeCommands("just a note", today);
assert(plain.text === "just a note", "plain text");
assert(plain.forDate === null, "plain text leaves forDate unset so the panel can use today");

const draft = Compose.parseComposeCommands("prep /draft", today);
assert(draft.draft === true, "/draft is parsed but the plugin will refuse to create drafts");

const highlighted = Compose.highlightComposeHtml("/title Tea <b>break</b>\nplain /todo", "#169f84");
assert(highlighted.indexOf("<b>") !== -1, "commands should be bold in the highlight");
assert(highlighted.indexOf("/title") !== -1, "highlight keeps the command text");
assert(highlighted.indexOf("<b>break</b>") === -1, "typed markup must not become rich text");
assert(highlighted.indexOf("&lt;b&gt;break&lt;/b&gt;") !== -1, "typed markup is escaped");
assert(highlighted.indexOf("/todo") !== -1, "later commands stay highlighted");

assert(Compose.extractHashtags("Take it easy #Life #life #x").join(",") === "life", "hashtags are unique and lowercased");
assert(Compose.extractGroupTags("file this -shop and +desk").join(",") === "-shop,+desk", "group tags keep their prefix");

const deskTags = Compose.deskTagsFromTasks([
  { title: "Walk", text: "outside #life", detail: "" },
  { title: "", text: "buy tea -shop #life", detail: "note #home" },
]);
assert(deskTags.hashtags.join(",") === "#life,#home", `desk hashtags: ${deskTags.hashtags.join(",")}`);
assert(deskTags.groups.join(",") === "-shop", `desk groups: ${deskTags.groups.join(",")}`);
assert(Compose.commonComposeChips().every((chip) => chip.label.charAt(0) === "/"), "common chips are slash commands");
assert(Compose.composeHelpCommands().some((chip) => chip.label === "/details"), "help lists /details");

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("compose.test.js ok");
