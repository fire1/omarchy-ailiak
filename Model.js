// Desk list, calendar marks, and untrusted-text helpers.
// Locale-free so the same file can run under node tests.

var MAX_TASKS = 200
var MAX_LABEL = 255
var MAX_ID = 128

function pad2(n) {
  return (n < 10 ? "0" : "") + n
}

function dateKey(year, month, day) {
  return year + "-" + pad2(Number(month) + 1) + "-" + pad2(day)
}

function keyForDate(date) {
  return dateKey(date.getFullYear(), date.getMonth(), date.getDate())
}

function validDayKey(value) {
  var s = String(value || "")
  if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return ""
  var y = Number(s.slice(0, 4))
  var m = Number(s.slice(5, 7))
  var d = Number(s.slice(8, 10))
  var dt = new Date(y, m - 1, d)
  if (dt.getFullYear() !== y || dt.getMonth() !== m - 1 || dt.getDate() !== d) return ""
  return s
}

function clip(text, max) {
  var s = String(text == null ? "" : text)
  if (s.length > max) return s.slice(0, max)
  return s
}

function neutralizeMarkup(text) {
  return String(text == null ? "" : text).replace(/</g, "\u2039").replace(/>/g, "\u203a")
}

function displayLabel(task) {
  if (!task) return ""
  var title = clip(task.title, 80).trim()
  var text = clip(task.text, MAX_LABEL).trim()
  if (title && text && title !== text) return title + " — " + text
  return title || text || ""
}

function sanitizeTask(raw) {
  if (!raw || typeof raw !== "object") return null
  var id = clip(raw.id, MAX_ID).trim()
  if (!id) return null
  var kind = clip(raw.kind || "task", 32)
  if (kind === "thread_note") return null
  return {
    id: id,
    kind: kind,
    title: clip(raw.title, 80),
    text: clip(raw.text, MAX_LABEL),
    detail: clip(raw.detail, 4000),
    forDate: validDayKey(raw.forDate),
    done: raw.done === true,
    pinned: raw.pinned === true
  }
}

function sanitizeTasks(list) {
  var src = Array.isArray(list) ? list : []
  var out = []
  for (var i = 0; i < src.length && out.length < MAX_TASKS; i++) {
    var task = sanitizeTask(src[i])
    if (task && !task.done) out.push(task)
  }
  return out
}

function tasksForDay(tasks, dayKey) {
  var day = validDayKey(dayKey)
  var out = []
  var src = Array.isArray(tasks) ? tasks : []
  for (var i = 0; i < src.length; i++) {
    if (src[i] && src[i].forDate === day) out.push(src[i])
  }
  return out
}

function marksByDay(tasks) {
  var marks = {}
  var src = Array.isArray(tasks) ? tasks : []
  for (var i = 0; i < src.length; i++) {
    var day = src[i] && src[i].forDate
    if (day) marks[day] = (marks[day] || 0) + 1
  }
  return marks
}

function noticeTasks(tasks, todayKey) {
  var today = validDayKey(todayKey)
  var out = []
  var src = Array.isArray(tasks) ? tasks : []
  if (!today) return out
  for (var i = 0; i < src.length; i++) {
    var task = src[i]
    if (!task) continue
    var day = validDayKey(task.forDate)
    if (!day || day < today) out.push(task)
  }
  out.sort(function(a, b) {
    var ad = validDayKey(a && a.forDate)
    var bd = validDayKey(b && b.forDate)
    if (ad && bd && ad !== bd) return ad < bd ? -1 : 1
    if (!ad && bd) return 1
    if (ad && !bd) return -1
    return 0
  })
  return out
}

function noticeCounts(tasks, todayKey) {
  var list = noticeTasks(tasks, todayKey)
  var overdue = 0
  var backlog = 0
  for (var i = 0; i < list.length; i++) {
    if (validDayKey(list[i] && list[i].forDate)) overdue += 1
    else backlog += 1
  }
  return { tasks: list, overdue: overdue, backlog: backlog, total: list.length }
}

function noticeIds(tasks, todayKey) {
  var list = noticeTasks(tasks, todayKey)
  var ids = []
  for (var i = 0; i < list.length; i++) {
    if (list[i] && list[i].id) ids.push(String(list[i].id))
  }
  return ids
}

function monthGrid(year, month, weekStart, todayKey) {
  var start = ((Math.round(Number(weekStart)) % 7) + 7) % 7
  if (!isFinite(start)) start = 1
  var leading = (new Date(Date.UTC(year, month, 1)).getUTCDay() - start + 7) % 7
  var cursor = new Date(Date.UTC(year, month, 1 - leading))
  var today = String(todayKey || "")
  var weeks = []
  for (var w = 0; w < 6; w++) {
    var days = []
    for (var d = 0; d < 7; d++) {
      var cellYear = cursor.getUTCFullYear()
      var cellMonth = cursor.getUTCMonth()
      var cellDay = cursor.getUTCDate()
      var key = dateKey(cellYear, cellMonth, cellDay)
      days.push({
        key: key,
        year: cellYear,
        month: cellMonth,
        day: cellDay,
        inMonth: cellMonth === month && cellYear === year,
        today: key === today
      })
      cursor.setUTCDate(cursor.getUTCDate() + 1)
    }
    weeks.push(days)
  }
  return weeks
}

function stepMonth(year, month, delta) {
  var target = new Date(Date.UTC(year, Number(month) + Number(delta), 1))
  return { year: target.getUTCFullYear(), month: target.getUTCMonth() }
}

function weekdayOrder(weekStart) {
  var start = ((Math.round(Number(weekStart)) % 7) + 7) % 7
  if (!isFinite(start)) start = 1
  var out = []
  for (var i = 0; i < 7; i++) out.push((start + i) % 7)
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    validDayKey: validDayKey,
    neutralizeMarkup: neutralizeMarkup,
    displayLabel: displayLabel,
    sanitizeTask: sanitizeTask,
    sanitizeTasks: sanitizeTasks,
    tasksForDay: tasksForDay,
    marksByDay: marksByDay,
    noticeTasks: noticeTasks,
    noticeCounts: noticeCounts,
    noticeIds: noticeIds,
    monthGrid: monthGrid,
    stepMonth: stepMonth,
    weekdayOrder: weekdayOrder,
    keyForDate: keyForDate
  }
}
