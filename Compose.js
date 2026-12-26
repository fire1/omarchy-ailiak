// Ailiak Desk slash dialect, ported from site/src/utils/composeCommands.ts.
// /draft and /tpl are ignored: the Agent API cannot create drafts.

var CMD_RE = /(?:^|\s)\/(title|details|detail|help|estimate|spend|spent|done|draft|tpl|from|date|todo)\b\s*/gi
var DURATION_UNIT_TOKEN = /^(\d+(?:\.\d+)?)(h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)\b/i
var DURATION_COLON_TOKEN = /^(\d+):(\d{1,2})(?::(\d{1,2}))?\b/
var DURATION_BARE_MINUTES = /^(\d+(?:\.\d+)?)\b/

function pad2(n) {
  return (n < 10 ? "0" : "") + n
}

function dateKeyFromDate(dt) {
  return dt.getFullYear() + "-" + pad2(dt.getMonth() + 1) + "-" + pad2(dt.getDate())
}

function todayKey() {
  return dateKeyFromDate(new Date())
}

function shiftDateKey(today, days) {
  var parts = String(today || "").split("-")
  var dt = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]), 12)
  dt.setDate(dt.getDate() + Number(days))
  return dateKeyFromDate(dt)
}

function toValidDateKey(y, m, d) {
  if (!isFinite(y) || !isFinite(m) || !isFinite(d)) return null
  if (y < 1000 || y > 9999 || m < 1 || m > 12 || d < 1 || d > 31) return null
  var dt = new Date(y, m - 1, d)
  if (dt.getFullYear() !== y || dt.getMonth() !== m - 1 || dt.getDate() !== d) return null
  return y + "-" + pad2(m) + "-" + pad2(d)
}

function parseForDateArg(raw, today) {
  var s = String(raw || "").trim().toLowerCase()
  var day = today || todayKey()
  if (!s) return null
  if (s === "today") return day
  if (s === "tomorrow") return shiftDateKey(day, 1)
  if (s === "yesterday") return shiftDateKey(day, -1)

  var full = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s)
  if (full) return toValidDateKey(Number(full[1]), Number(full[2]), Number(full[3]))

  var shortYear = /^(\d{2})-(\d{2})-(\d{2})$/.exec(s)
  if (shortYear) {
    var century = Math.floor(Number(day.slice(0, 4)) / 100) * 100
    return toValidDateKey(century + Number(shortYear[1]), Number(shortYear[2]), Number(shortYear[3]))
  }

  var monthDay = /^(\d{1,2})-(\d{1,2})$/.exec(s)
  if (monthDay) return toValidDateKey(Number(day.slice(0, 4)), Number(monthDay[1]), Number(monthDay[2]))

  var rel = /^([+-])(\d+)$/.exec(s)
  if (rel) {
    var n = Number(rel[2])
    if (!isFinite(n)) return null
    return shiftDateKey(day, rel[1] === "-" ? -n : n)
  }
  return null
}

function parseDurationToSeconds(raw) {
  var s = String(raw || "").trim().toLowerCase()
  if (!s) return 0

  var colon = /^(\d+):(\d{1,2})(?::(\d{1,2}))?$/.exec(s)
  if (colon) {
    var a = Number(colon[1])
    var b = Number(colon[2])
    var c = colon[3] != null ? Number(colon[3]) : null
    if (c != null) return Math.max(0, a * 3600 + b * 60 + c)
    return Math.max(0, a * 3600 + b * 60)
  }

  if (/^\d+(\.\d+)?$/.test(s)) return Math.max(0, Math.round(parseFloat(s) * 60))

  var total = 0
  var matched = false
  var unitRe = /(\d+(?:\.\d+)?)\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)\b/g
  var m
  while ((m = unitRe.exec(s)) !== null) {
    matched = true
    var n = parseFloat(m[1])
    var u = m[2]
    if (u.charAt(0) === "h") total += n * 3600
    else if (u.charAt(0) === "m") total += n * 60
    else total += n
  }
  return matched ? Math.max(0, Math.round(total)) : 0
}

function isDetailsBlockCmd(cmd) {
  return cmd === "details" || cmd === "detail"
}

function isDetailsFieldCmd(cmd) {
  return isDetailsBlockCmd(cmd) || cmd === "help"
}

function findCmdHits(source) {
  var hits = []
  CMD_RE.lastIndex = 0
  var m
  while ((m = CMD_RE.exec(source)) !== null) {
    var full = m[0]
    var slashAt = full.lastIndexOf("/")
    hits.push({
      cmd: m[1].toLowerCase(),
      matchStart: m.index,
      cmdStart: m.index + slashAt,
      contentStart: m.index + full.length
    })
  }
  return hits
}

function endOfToken(source, contentStart) {
  var i = contentStart
  while (i < source.length && !/\s/.test(source.charAt(i))) i += 1
  return i
}

function endOfDuration(source, contentStart) {
  var i = contentStart
  var consumed = false

  function skipSpace() {
    while (i < source.length && /[ \t]/.test(source.charAt(i))) i += 1
  }

  skipSpace()
  var colon = DURATION_COLON_TOKEN.exec(source.slice(i))
  if (colon) return i + colon[0].length

  for (;;) {
    skipSpace()
    var unit = DURATION_UNIT_TOKEN.exec(source.slice(i))
    if (!unit) break
    i += unit[0].length
    consumed = true
  }
  if (consumed) return i

  skipSpace()
  var bare = DURATION_BARE_MINUTES.exec(source.slice(i))
  if (bare) return i + bare[0].length
  return contentStart
}

function endOfTitle(source, contentStart) {
  var nl = source.indexOf("\n", contentStart)
  return nl < 0 ? source.length : nl
}

function valueEndForComposeCmd(cmd, source, contentStart) {
  if (cmd === "done" || cmd === "todo") return contentStart
  if (cmd === "from" || cmd === "date") return endOfToken(source, contentStart)
  if (cmd === "estimate" || cmd === "spend" || cmd === "spent") return endOfDuration(source, contentStart)
  if (cmd === "title" || cmd === "help" || cmd === "draft" || cmd === "tpl") return endOfTitle(source, contentStart)
  if (isDetailsBlockCmd(cmd)) return source.length
  return contentStart
}

function resolveComposeHits(source) {
  var raw = findCmdHits(source)
  var out = []
  for (var i = 0; i < raw.length; i++) {
    var hit = raw[i]
    var inside = false
    for (var j = 0; j < out.length; j++) {
      if (hit.cmdStart < out[j].valueEnd && hit.cmdStart >= out[j].contentStart) {
        inside = true
        break
      }
    }
    if (inside) continue
    var valueEnd = valueEndForComposeCmd(hit.cmd, source, hit.contentStart)
    out.push({
      cmd: hit.cmd,
      matchStart: hit.matchStart,
      cmdStart: hit.cmdStart,
      contentStart: hit.contentStart,
      valueEnd: valueEnd
    })
    if (isDetailsBlockCmd(hit.cmd)) break
  }
  return out
}

function collectBody(source, hits) {
  if (!hits.length) return source
  var chunks = []
  var cursor = 0
  for (var i = 0; i < hits.length; i++) {
    var hit = hits[i]
    if (hit.cmdStart > cursor) chunks.push(source.slice(cursor, hit.cmdStart))
    cursor = Math.max(cursor, hit.valueEnd)
    if (source.charAt(cursor) === "\n") cursor += 1
  }
  if (cursor < source.length) chunks.push(source.slice(cursor))
  return chunks.join(" ")
}

function parseComposeCommands(raw, today) {
  var source = String(raw || "")
  var day = today || todayKey()
  var empty = {
    title: "",
    detail: "",
    text: "",
    estimateSeconds: 0,
    spentSeconds: 0,
    done: false,
    draft: false,
    forDate: null
  }

  var hits = resolveComposeHits(source)
  if (!hits.length) {
    empty.text = source.trim().slice(0, 255)
    return empty
  }

  var title = ""
  var detail = ""
  var estimateSeconds = 0
  var spentSeconds = 0
  var done = false
  var draft = false
  var forDate = null

  for (var i = 0; i < hits.length; i++) {
    var hit = hits[i]
    var content = source.slice(hit.contentStart, hit.valueEnd).trim()
    var cmd = hit.cmd
    if (cmd === "title") title = content.slice(0, 80)
    else if (isDetailsFieldCmd(cmd)) detail = content.slice(0, 4000)
    else if (cmd === "estimate") estimateSeconds = parseDurationToSeconds(content)
    else if (cmd === "spend" || cmd === "spent") spentSeconds = parseDurationToSeconds(content)
    else if (cmd === "done") done = true
    else if (cmd === "draft" || cmd === "tpl") {
      draft = true
      if (content && !title) title = content.slice(0, 80)
    } else if (cmd === "todo") {
      forDate = shiftDateKey(day, 1)
    } else if (cmd === "from" || cmd === "date") {
      forDate = parseForDateArg(content, day)
    }
  }

  var text = collectBody(source, hits).replace(/\s+/g, " ").trim().slice(0, 255)
  return {
    title: title,
    detail: detail,
    text: text,
    estimateSeconds: estimateSeconds,
    spentSeconds: spentSeconds,
    done: done,
    draft: draft,
    forDate: forDate
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    todayKey: todayKey,
    shiftDateKey: shiftDateKey,
    parseForDateArg: parseForDateArg,
    parseDurationToSeconds: parseDurationToSeconds,
    parseComposeCommands: parseComposeCommands
  }
}
