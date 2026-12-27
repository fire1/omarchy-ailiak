// Spoken compose commands, ported from site/src/utils/voiceCompose.ts.
// A transcript that starts with the language mark ("add" in English) becomes
// slash commands. Anything else stays plain dictation.

var MONTH_INDEX = {
  january: 1, jan: 1, february: 2, feb: 2, march: 3, mar: 3, april: 4, apr: 4,
  may: 5, june: 6, jun: 6, july: 7, jul: 7, august: 8, aug: 8, september: 9,
  sep: 9, sept: 9, october: 10, oct: 10, november: 11, nov: 11, december: 12, dec: 12
}
var WEEKDAY_INDEX = {
  sunday: 0, sun: 0, monday: 1, mon: 1, tuesday: 2, tue: 2, tues: 2,
  wednesday: 3, wed: 3, thursday: 4, thu: 4, thur: 4, thurs: 4,
  friday: 5, fri: 5, saturday: 6, sat: 6
}

function pad2(n) { return (n < 10 ? "0" : "") + n }

function dateKeyFromDate(dt) {
  return dt.getFullYear() + "-" + pad2(dt.getMonth() + 1) + "-" + pad2(dt.getDate())
}

function todayKey() { return dateKeyFromDate(new Date()) }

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

function weekdayDateKey(name, today) {
  var want = WEEKDAY_INDEX[name]
  if (want == null) return null
  var parts = String(today || "").split("-")
  var dt = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]), 12)
  var delta = (want - dt.getDay() + 7) % 7
  return shiftDateKey(today, delta)
}

function parseVoiceDateArg(raw, today) {
  var s = String(raw || "").trim().toLowerCase()
  var day = today || todayKey()
  if (!s) return null
  if (s === "today") return day
  if (s === "tomorrow") return shiftDateKey(day, 1)
  if (s === "yesterday") return shiftDateKey(day, -1)
  var weekday = weekdayDateKey(s, day)
  if (weekday) return weekday
  var full = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s)
  if (full) return toValidDateKey(Number(full[1]), Number(full[2]), Number(full[3]))
  var monthDay = /^(\d{1,2})-(\d{1,2})$/.exec(s)
  if (monthDay) return toValidDateKey(Number(day.slice(0, 4)), Number(monthDay[1]), Number(monthDay[2]))
  return null
}

function cleanToken(token) {
  return String(token || "").replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}']+$/gu, "")
}

function fold(value) {
  return cleanToken(value).toLocaleLowerCase()
}

function stripOrdinal(token) {
  return String(token || "").replace(/(st|nd|rd|th)$/i, "")
}

var SPEECH_LANG_OPTIONS = [
  { id: "en", code: "EN", label: "English" },
  { id: "bg", code: "BG", label: "Bulgarian" },
  { id: "de", code: "DE", label: "German" },
  { id: "es", code: "ES", label: "Spanish" },
  { id: "fr", code: "FR", label: "French" },
  { id: "it", code: "IT", label: "Italian" },
  { id: "ru", code: "RU", label: "Russian" },
  { id: "tr", code: "TR", label: "Turkish" },
  { id: "el", code: "EL", label: "Greek" },
  { id: "ro", code: "RO", label: "Romanian" },
  { id: "pl", code: "PL", label: "Polish" },
  { id: "et", code: "ET", label: "Estonian" },
  { id: "fi", code: "FI", label: "Finnish" },
  { id: "hu", code: "HU", label: "Hungarian" },
  { id: "cs", code: "CS", label: "Czech" }
]

function isSpeechLangId(value) {
  var id = String(value || "")
  for (var i = 0; i < SPEECH_LANG_OPTIONS.length; i++) {
    if (SPEECH_LANG_OPTIONS[i].id === id) return true
  }
  return false
}

function speechLangOption(id) {
  var want = isSpeechLangId(id) ? String(id) : "en"
  for (var i = 0; i < SPEECH_LANG_OPTIONS.length; i++) {
    if (SPEECH_LANG_OPTIONS[i].id === want) return SPEECH_LANG_OPTIONS[i]
  }
  return SPEECH_LANG_OPTIONS[0]
}

function speechLangOptions() {
  return SPEECH_LANG_OPTIONS.slice()
}

function uniqueSpeechLangIds(ids) {
  var seen = {}
  var out = []
  if (!ids || !ids.length) return out
  for (var i = 0; i < ids.length; i++) {
    var id = String(ids[i] || "")
    if (!isSpeechLangId(id) || seen[id]) continue
    seen[id] = true
    out.push(id)
  }
  return out
}

function normalizeSpeechLangPref(raw) {
  var selected = uniqueSpeechLangIds(raw && raw.selected)
  if (!selected.length) selected = ["en"]
  var active = raw && isSpeechLangId(raw.active) ? String(raw.active) : selected[0]
  if (selected.indexOf(active) === -1) active = selected[0]
  return { selected: selected, active: active }
}

function speechLangChoices(selected) {
  var ids = uniqueSpeechLangIds(selected)
  if (!ids.length) ids = ["en"]
  var out = []
  for (var i = 0; i < ids.length; i++) out.push(speechLangOption(ids[i]))
  return out
}

function voicePack(lang) {
  var id = isSpeechLangId(lang) ? String(lang) : "en"
  return DEFAULT_VOICE_COMMANDS[id] || DEFAULT_VOICE_COMMANDS.en
}

function voiceHelpDateWord(lang, english) {
  var word = String(english || "")
  var id = isSpeechLangId(lang) ? String(lang) : "en"
  if (id === "en" || !word) return word
  var aliases = VOICE_DATE_ALIASES[id] || {}
  for (var key in aliases) {
    if (aliases[key] === word) return key
  }
  return word
}

function fieldKind(token, pack) {
  var key = fold(token)
  if (!key) return null
  if (key === fold(pack.title) || key === "title") return "title"
  if (key === fold(pack.date) || key === fold(pack.from) || key === "date" || key === "from") return "date"
  return null
}

function startsWithKeyword(spoken, keyword) {
  var raw = String(spoken || "").trim()
  var key = String(keyword || "").trim()
  if (!raw || !key) return false
  if (raw.toLocaleLowerCase().indexOf(key.toLocaleLowerCase()) !== 0) return false
  var next = raw.charAt(key.length)
  return !next || /[\s,:;.!?]/.test(next)
}

function stripKeyword(spoken, keyword) {
  return String(spoken || "").trim().slice(String(keyword || "").trim().length).replace(/^[:,]?\s*/, "").trim()
}

function monthDayKey(month, day, today) {
  var year = Number(String(today).slice(0, 4))
  return toValidDateKey(year, month, day)
}

function translateDatePhrase(phrase, lang) {
  if (!lang || lang === "en") return phrase
  var aliases = VOICE_DATE_ALIASES[lang] || {}
  return String(phrase || "").split(/\s+/).map(function(token) {
    var key = fold(token)
    return aliases[key] || token
  }).join(" ")
}

function normalizeVoiceDate(phrase, today, lang) {
  var day = today || todayKey()
  var raw = translateDatePhrase(String(phrase || "").trim().replace(/,/g, " ").replace(/\s+/g, " "), lang)
  if (!raw) return null
  var lowerRaw = raw.toLowerCase()
  if (lowerRaw === "today" || lowerRaw === "tomorrow" || lowerRaw === "yesterday") return lowerRaw
  var direct = parseVoiceDateArg(raw, day)
  if (direct) return direct
  var next = /^next\s+(.+)$/.exec(raw.toLowerCase())
  if (next) {
    var found = parseVoiceDateArg(next[1], day)
    if (!found) return null
    return found === day ? shiftDateKey(day, 7) : found
  }
  var parts = raw.toLowerCase().split(" ").map(stripOrdinal).filter(Boolean)
  if (parts.length === 2) {
    var monthFirst = MONTH_INDEX[parts[0]]
    var dayFirst = Number(parts[0])
    var monthSecond = MONTH_INDEX[parts[1]]
    var daySecond = Number(parts[1])
    if (monthFirst && isFinite(daySecond)) return monthDayKey(monthFirst, daySecond, day)
    if (monthSecond && isFinite(dayFirst)) return monthDayKey(monthSecond, dayFirst, day)
  }
  return null
}

function takeUntilField(tokens, start, pack) {
  var bits = []
  var i = start
  while (i < tokens.length && !fieldKind(tokens[i], pack)) {
    bits.push(tokens[i])
    i += 1
  }
  return { value: bits.join(" ").trim(), next: i }
}

function rewriteVoiceCompose(spoken, today, lang) {
  var raw = String(spoken || "").trim()
  var id = isSpeechLangId(lang) ? String(lang) : "en"
  var pack = voicePack(id)
  var day = today || todayKey()
  if (!raw || !startsWithKeyword(raw, pack.mark)) return raw
  var rest = stripKeyword(raw, pack.mark)
  var titleAlt = [pack.title, "title"].map(function(w) {
    return w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  }).join("|")
  var dateAlt = [pack.date, pack.from, "date", "from"].map(function(w) {
    return w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  }).join("|")
  rest = rest.replace(new RegExp("^(?:a|the)\\s+(?=(?:" + titleAlt + "|" + dateAlt + ")(?:\\s|$))", "i"), "")
  if (!rest) return ""
  var tokens = rest.split(/\s+/).filter(Boolean)
  var body = []
  var title = ""
  var from = ""
  var i = 0
  while (i < tokens.length) {
    var kind = fieldKind(tokens[i], pack)
    if (kind === "title") {
      var takenTitle = takeUntilField(tokens, i + 1, pack)
      if (takenTitle.value) title = takenTitle.value
      i = takenTitle.next
    } else if (kind === "date") {
      var takenDate = takeUntilField(tokens, i + 1, pack)
      if (takenDate.value) from = normalizeVoiceDate(takenDate.value, day, id) || takenDate.value
      i = takenDate.next
    } else {
      body.push(tokens[i])
      i += 1
    }
  }
  var lines = []
  var note = body.join(" ").trim()
  if (note) lines.push(note)
  if (from) lines.push("/from " + from)
  if (title) lines.push("/title " + title)
  return lines.join("\n")
}


function aliasTable(pairs) {
  var next = {}
  for (var i = 0; i < pairs.length; i++) next[String(pairs[i][0]).toLocaleLowerCase()] = pairs[i][1]
  return next
}
var WEEKDAYS_EN = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
function weekdayPairs(names) {
  var out = []
  for (var i = 0; i < names.length; i++) out.push([names[i], WEEKDAYS_EN[i]])
  return out
}
function monthPairs(names) {
  var months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
  var out = []
  for (var i = 0; i < names.length; i++) out.push([names[i], months[i]])
  return out
}

var DEFAULT_VOICE_COMMANDS = {
  en: {
    mark: 'add', title: 'title', date: 'date', from: 'from',
  },
  bg: {
    mark: 'добави', title: 'заглавие', date: 'дата', from: 'от',
  },
  de: {
    mark: 'neu', title: 'Titel', date: 'Datum', from: 'ab',
  },
  es: {
    mark: 'añade', title: 'título', date: 'fecha', from: 'desde',
  },
  fr: {
    mark: 'ajoute', title: 'titre', date: 'date', from: 'pour',
  },
  it: {
    mark: 'aggiungi', title: 'titolo', date: 'data', from: 'da',
  },
  ru: {
    mark: 'добавь', title: 'название', date: 'дата', from: 'от',
  },
  tr: {
    mark: 'ekle', title: 'başlık', date: 'tarih', from: 'itibaren',
  },
  el: {
    mark: 'πρόσθεσε', title: 'τίτλος', date: 'ημερομηνία', from: 'από',
  },
  ro: {
    mark: 'adaugă', title: 'titlu', date: 'dată', from: 'din',
  },
  pl: {
    mark: 'dodaj', title: 'tytuł', date: 'data', from: 'od',
  },
  et: {
    mark: 'lisa', title: 'pealkiri', date: 'kuupäev', from: 'alates',
  },
  fi: {
    mark: 'lisää', title: 'otsikko', date: 'päivä', from: 'alkaen',
  },
  hu: {
    mark: 'hozzáad', title: 'cím', date: 'dátum', from: 'tól',
  },
  cs: {
    mark: 'přidej', title: 'název', date: 'datum', from: 'od',
  },
};


var VOICE_DATE_ALIASES = {
  en: {},
  bg: aliasTable([
    ['днес', 'today'],
    ['утре', 'tomorrow'],
    ['вчера', 'yesterday'],
    ['следващ', 'next'],
    ['следващия', 'next'],
    ['следващата', 'next'],
    ...weekdayPairs([
      'неделя', 'понеделник', 'вторник', 'сряда', 'четвъртък', 'петък', 'събота',
    ]),
    ...monthPairs([
      'януари', 'февруари', 'март', 'април', 'май', 'юни',
      'юли', 'август', 'септември', 'октомври', 'ноември', 'декември',
    ]),
  ]),
  de: aliasTable([
    ['heute', 'today'],
    ['morgen', 'tomorrow'],
    ['gestern', 'yesterday'],
    ['nächsten', 'next'],
    ['nächste', 'next'],
    ['nächster', 'next'],
    ...weekdayPairs([
      'Sonntag', 'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag',
    ]),
    ...monthPairs([
      'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
      'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
    ]),
  ]),
  es: aliasTable([
    ['hoy', 'today'],
    ['mañana', 'tomorrow'],
    ['ayer', 'yesterday'],
    ['próximo', 'next'],
    ['próxima', 'next'],
    ...weekdayPairs([
      'domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado',
    ]),
    ...monthPairs([
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ]),
  ]),
  fr: aliasTable([
    ["aujourd'hui", 'today'],
    ['aujourdhui', 'today'],
    ['demain', 'tomorrow'],
    ['hier', 'yesterday'],
    ['prochain', 'next'],
    ['prochaine', 'next'],
    ...weekdayPairs([
      'dimanche', 'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi',
    ]),
    ...monthPairs([
      'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
      'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre',
    ]),
  ]),
  it: aliasTable([
    ['oggi', 'today'],
    ['domani', 'tomorrow'],
    ['ieri', 'yesterday'],
    ['prossimo', 'next'],
    ['prossima', 'next'],
    ...weekdayPairs([
      'domenica', 'lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato',
    ]),
    ...monthPairs([
      'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
      'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
    ]),
  ]),
  ru: aliasTable([
    ['сегодня', 'today'],
    ['завтра', 'tomorrow'],
    ['вчера', 'yesterday'],
    ['следующий', 'next'],
    ['следующая', 'next'],
    ...weekdayPairs([
      'воскресенье', 'понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота',
    ]),
    ...monthPairs([
      'январь', 'февраль', 'март', 'апрель', 'май', 'июнь',
      'июль', 'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь',
    ]),
  ]),
  tr: aliasTable([
    ['bugün', 'today'],
    ['yarın', 'tomorrow'],
    ['dün', 'yesterday'],
    ['gelecek', 'next'],
    ...weekdayPairs([
      'pazar', 'pazartesi', 'salı', 'çarşamba', 'perşembe', 'cuma', 'cumartesi',
    ]),
    ...monthPairs([
      'ocak', 'şubat', 'mart', 'nisan', 'mayıs', 'haziran',
      'temmuz', 'ağustos', 'eylül', 'ekim', 'kasım', 'aralık',
    ]),
  ]),
  el: aliasTable([
    ['σήμερα', 'today'],
    ['αύριο', 'tomorrow'],
    ['χθες', 'yesterday'],
    ['επόμενη', 'next'],
    ['επόμενο', 'next'],
    ...weekdayPairs([
      'Κυριακή', 'Δευτέρα', 'Τρίτη', 'Τετάρτη', 'Πέμπτη', 'Παρασκευή', 'Σάββατο',
    ]),
    ...monthPairs([
      'Ιανουάριος', 'Φεβρουάριος', 'Μάρτιος', 'Απρίλιος', 'Μάιος', 'Ιούνιος',
      'Ιούλιος', 'Αύγουστος', 'Σεπτέμβριος', 'Οκτώβριος', 'Νοέμβριος', 'Δεκέμβριος',
    ]),
  ]),
  ro: aliasTable([
    ['azi', 'today'],
    ['astăzi', 'today'],
    ['mâine', 'tomorrow'],
    ['ieri', 'yesterday'],
    ['viitoare', 'next'],
    ...weekdayPairs([
      'duminică', 'luni', 'marți', 'miercuri', 'joi', 'vineri', 'sâmbătă',
    ]),
    ...monthPairs([
      'ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie',
      'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie',
    ]),
  ]),
  pl: aliasTable([
    ['dziś', 'today'],
    ['dzisiaj', 'today'],
    ['jutro', 'tomorrow'],
    ['wczoraj', 'yesterday'],
    ['następny', 'next'],
    ['następna', 'next'],
    ...weekdayPairs([
      'niedziela', 'poniedziałek', 'wtorek', 'środa', 'czwartek', 'piątek', 'sobota',
    ]),
    ...monthPairs([
      'styczeń', 'luty', 'marzec', 'kwiecień', 'maj', 'czerwiec',
      'lipiec', 'sierpień', 'wrzesień', 'październik', 'listopad', 'grudzień',
    ]),
  ]),
  et: aliasTable([
    ['täna', 'today'],
    ['homme', 'tomorrow'],
    ['eile', 'yesterday'],
    ['järgmine', 'next'],
    ...weekdayPairs([
      'pühapäev', 'esmaspäev', 'teisipäev', 'kolmapäev', 'neljapäev', 'reede', 'laupäev',
    ]),
    ...monthPairs([
      'jaanuar', 'veebruar', 'märts', 'aprill', 'mai', 'juuni',
      'juuli', 'august', 'september', 'oktoober', 'november', 'detsember',
    ]),
  ]),
  fi: aliasTable([
    ['tänään', 'today'],
    ['huomenna', 'tomorrow'],
    ['eilen', 'yesterday'],
    ['ensi', 'next'],
    ...weekdayPairs([
      'sunnuntai', 'maanantai', 'tiistai', 'keskiviikko', 'torstai', 'perjantai', 'lauantai',
    ]),
    ...monthPairs([
      'tammikuu', 'helmikuu', 'maaliskuu', 'huhtikuu', 'toukokuu', 'kesäkuu',
      'heinäkuu', 'elokuu', 'syyskuu', 'lokakuu', 'marraskuu', 'joulukuu',
    ]),
  ]),
  hu: aliasTable([
    ['ma', 'today'],
    ['holnap', 'tomorrow'],
    ['tegnap', 'yesterday'],
    ['következő', 'next'],
    ...weekdayPairs([
      'vasárnap', 'hétfő', 'kedd', 'szerda', 'csütörtök', 'péntek', 'szombat',
    ]),
    ...monthPairs([
      'január', 'február', 'március', 'április', 'május', 'június',
      'július', 'augusztus', 'szeptember', 'október', 'november', 'december',
    ]),
  ]),
  cs: aliasTable([
    ['dnes', 'today'],
    ['zítra', 'tomorrow'],
    ['včera', 'yesterday'],
    ['příští', 'next'],
    ...weekdayPairs([
      'neděle', 'pondělí', 'úterý', 'středa', 'čtvrtek', 'pátek', 'sobota',
    ]),
    ...monthPairs([
      'leden', 'únor', 'březen', 'duben', 'květen', 'červen',
      'červenec', 'srpen', 'září', 'říjen', 'listopad', 'prosinec',
    ]),
  ]),
};


if (typeof module !== "undefined") {
  module.exports = {
    rewriteVoiceCompose: rewriteVoiceCompose,
    normalizeVoiceDate: normalizeVoiceDate,
    voicePack: voicePack,
    speechLangOptions: speechLangOptions,
    speechLangOption: speechLangOption,
    speechLangChoices: speechLangChoices,
    normalizeSpeechLangPref: normalizeSpeechLangPref,
    isSpeechLangId: isSpeechLangId,
    voiceHelpDateWord: voiceHelpDateWord
  }
}
