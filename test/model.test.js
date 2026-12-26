#!/usr/bin/env node
"use strict";

const Model = require("../Model.js");

const failures = [];

function assert(cond, msg) {
  if (!cond) failures.push(msg);
}

const markup = '<img src="https://example.invalid/tracker">Buy milk';
const task = Model.sanitizeTask({
  id: "abc",
  kind: "task",
  title: markup,
  text: markup,
  forDate: "2026-12-26",
  done: false,
});
assert(task !== null, "sanitize keeps a normal task");
assert(task.title === markup, "sanitize keeps markup as literal text");
assert(Model.displayLabel(task).indexOf("<img") !== -1, "display label keeps the raw characters");
assert(
  Model.neutralizeMarkup(markup).indexOf("<") === -1,
  "neutralizeMarkup must strip angle brackets for AutoText sinks",
);
assert(
  Model.neutralizeMarkup(markup).indexOf("img src=") !== -1,
  "neutralizeMarkup keeps the rest of the string",
);

assert(Model.sanitizeTask({ id: "n1", kind: "thread_note", text: "note" }) === null, "thread notes stay off the desk list");
assert(Model.sanitizeTask({ title: "no id" }) === null, "tasks without id are dropped");
assert(Model.validDayKey("2026-02-31") === "", "invalid calendar day rejected");
assert(Model.validDayKey("2026-12-26") === "2026-12-26", "valid day key");

const tasks = Model.sanitizeTasks([
  { id: "1", text: "today", forDate: "2026-12-26" },
  { id: "2", text: "later", forDate: "2026-12-27" },
  { id: "3", kind: "thread_note", text: "skip", forDate: "2026-12-26" },
  { id: "4", text: "done", forDate: "2026-12-26", done: true },
]);
assert(tasks.length === 2, `expected 2 open desk tasks, got ${tasks.length}`);
assert(Model.tasksForDay(tasks, "2026-12-26").length === 1, "today filter");
const marks = Model.marksByDay(tasks);
assert(marks["2026-12-26"] === 1 && marks["2026-12-27"] === 1, "calendar marks");

const noticeSrc = Model.sanitizeTasks([
  { id: "past-b", text: "later past", forDate: "2026-12-24" },
  { id: "past-a", text: "earlier past", forDate: "2026-12-20" },
  { id: "pool", text: "unscheduled" },
  { id: "today", text: "today", forDate: "2026-12-26" },
  { id: "future", text: "later", forDate: "2026-12-27" },
  { id: "note", kind: "thread_note", text: "skip" },
]);
const notice = Model.noticeTasks(noticeSrc, "2026-12-26");
assert(notice.map((t) => t.id).join(",") === "past-a,past-b,pool", `notice order, got ${notice.map((t) => t.id)}`);
const counts = Model.noticeCounts(noticeSrc, "2026-12-26");
assert(counts.overdue === 2 && counts.backlog === 1 && counts.total === 3, "notice counts");
assert(Model.noticeIds(noticeSrc, "2026-12-26").join(",") === "past-a,past-b,pool", "notice ids");
assert(Model.noticeTasks(noticeSrc, "nope").length === 0, "invalid today yields no notice");

const grid = Model.monthGrid(2026, 11, 1, "2026-12-26");
assert(grid.length === 6 && grid[0].length === 7, "month grid is 6x7");
const todayCells = grid.flat().filter((c) => c.today);
assert(todayCells.length === 1 && todayCells[0].key === "2026-12-26", "today is marked once");

if (failures.length) {
  console.error(failures.join("\n"));
  process.exit(1);
}
console.log("model.test.js ok");
