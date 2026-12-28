import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Compose.js" as Compose
import "Model.js" as Model
import "Voice.js" as Voice

Panel {
  id: root
  moduleName: "fire1.ailiak"
  ipcTarget: "fire1.ailiak"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool expanded: false
  property bool composeHelpOpen: false
  property bool hasToken: false
  property string handle: ""
  property string statusText: ""
  property string errorText: ""
  property bool busy: false
  property bool calendarVisible: false
  property string noticeDismissedDay: ""
  property date today: new Date()
  readonly property string todayKey: Model.keyForDate(today)
  property string selectedDay: todayKey
  property int viewYear: today.getFullYear()
  property int viewMonth: today.getMonth()
  property var allTasks: []
  property var jobQueue: []
  property string currentOp: ""
  property string pendingPayload: ""
  property string voicePhase: "idle"
  property string voiceOp: ""
  property string pendingVoiceText: ""
  property int voiceApplySeq: 0
  property string speechLang: "en"
  property var speechSelected: ["en"]
  property bool speechLangMenuOpen: false
  property bool voiceModelMissing: false
  property bool voiceInstalling: false
  readonly property var speechLangChoices: Voice.speechLangChoices(speechSelected)
  readonly property var speechPack: Voice.voicePack(speechLang)
  readonly property string speechLangCode: Voice.speechLangOption(speechLang).code
  readonly property string speechLangLabel: Voice.speechLangOption(speechLang).label
  readonly property string speechTomorrow: Voice.voiceHelpDateWord(speechLang, "tomorrow")
  readonly property string speechFriday: Voice.voiceHelpDateWord(speechLang, "friday")
  readonly property string voiceHelpText: strings.t("voice.help")
    .arg(speechPack.mark).arg(speechPack.title).arg(speechPack.date).arg(speechPack.from)
  readonly property string voiceHelpBody: strings.t("help.voice.body")
    .arg(speechPack.mark).arg(speechPack.title).arg(speechPack.date).arg(speechPack.from)
    .arg(speechTomorrow).arg(speechFriday)

  readonly property var dayTasks: Model.tasksForDay(allTasks, selectedDay)
  readonly property var deskTags: Compose.deskTagsFromTasks(allTasks)
  readonly property var commonComposeChips: Compose.commonComposeChips()
  readonly property var helpComposeCommands: Compose.composeHelpCommands()
  readonly property var dayMarks: Model.marksByDay(allTasks)
  readonly property var noticeInfo: Model.noticeCounts(allTasks, todayKey)
  readonly property bool showNotice: root.hasToken
    && root.selectedDay === root.todayKey
    && root.noticeDismissedDay !== root.todayKey
    && root.noticeInfo.total > 0
  readonly property string noticeLead: {
    var overdue = root.noticeInfo.overdue
    var backlog = root.noticeInfo.backlog
    if (overdue > 0 && backlog > 0) {
      return strings.t("notice.both")
        .arg(Commons.I18n.formatNumber(overdue))
        .arg(Commons.I18n.formatNumber(backlog))
    }
    if (overdue > 0) {
      return strings.tn("notice.overdue", overdue).arg(Commons.I18n.formatNumber(overdue))
    }
    return strings.tn("notice.backlog", backlog).arg(Commons.I18n.formatNumber(backlog))
  }
  readonly property var labelLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int weekStart: labelLocale.firstDayOfWeek
  readonly property var weeks: Model.monthGrid(viewYear, viewMonth, weekStart, todayKey)
  readonly property string monthYearLabel: labelLocale.standaloneMonthName(viewMonth, Locale.LongFormat)
    + " " + viewYear

  function helperPath() {
    var url = Qt.resolvedUrl("bin/ailiak-mcp").toString()
    if (url.indexOf("file://") === 0) return decodeURIComponent(url.substring(7))
    return url
  }

  function voiceHelperPath() {
    var url = Qt.resolvedUrl("bin/ailiak-voice").toString()
    if (url.indexOf("file://") === 0) return decodeURIComponent(url.substring(7))
    return url
  }

  function voiceErrorText(code) {
    if (code === "missing") return strings.t("voice.error.missing")
    if (code === "busy") return strings.t("voice.error.busy")
    if (code === "empty") return strings.t("voice.error.empty")
    if (code === "model") return strings.t("voice.error.model")
    if (code === "profile") return strings.t("voice.error.profile")
    if (code === "install") return strings.t("voice.error.install")
    return strings.t("voice.error.failed")
  }

  function saveSpeechLang(lang) {
    var next = Voice.isSpeechLangId(lang) ? String(lang) : "en"
    root.speechLang = next
    if (voiceLangProc.running) voiceLangProc.running = false
    voiceLangOp = "set"
    voiceLangProc.command = [root.voiceHelperPath(), "lang", next]
    voiceLangProc.running = true
  }

  function applySpeechSettings(speech) {
    var pref = Voice.normalizeSpeechLangPref(speech)
    root.speechSelected = pref.selected
    root.speechLang = pref.active
    root.saveSpeechLang(root.speechLang)
    root.checkVoiceReady()
  }

  function pickSpeechLang(lang) {
    if (root.voiceInstalling) return
    if (root.voicePhase === "recording") root.cancelVoice()
    else if (root.voicePhase !== "idle") return
    if (root.speechSelected.indexOf(lang) === -1) return
    root.saveSpeechLang(lang)
    root.speechLangMenuOpen = false
    root.enqueue({ op: "set-speech-active", active: lang })
    root.checkVoiceReady()
  }

  function cycleSpeechLang() {
    if (root.voiceInstalling || root.voicePhase !== "idle") return
    var choices = root.speechLangChoices
    if (!choices || choices.length < 2) return
    var index = 0
    for (var i = 0; i < choices.length; i++) {
      if (choices[i].id === root.speechLang) {
        index = i
        break
      }
    }
    root.pickSpeechLang(choices[(index + 1) % choices.length].id)
  }

  function handleVoiceLangReply(raw) {
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }
    if (data && data.ok === true && Voice.isSpeechLangId(data.lang)
        && root.speechSelected.indexOf(String(data.lang)) !== -1) {
      root.speechLang = String(data.lang)
    }
    root.voiceLangOp = ""
  }

  function checkVoiceReady() {
    if (root.voiceInstalling) return
    if (root.speechLang === "en") {
      root.voiceModelMissing = false
      return
    }
    if (voiceReadyProc.running) voiceReadyProc.running = false
    voiceReadyProc.command = [root.voiceHelperPath(), "ready", root.speechLang]
    voiceReadyProc.running = true
  }

  function handleVoiceReadyReply(raw) {
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }
    if (data && data.ok === true) {
      root.voiceModelMissing = false
      if (root.errorText === strings.t("voice.error.model")) root.errorText = ""
      return
    }
    if (data && data.error === "model") {
      root.voiceModelMissing = true
      root.errorText = ""
      root.expanded = true
      return
    }
    root.voiceModelMissing = false
  }

  function installVoiceLang() {
    if (root.voiceInstalling || voiceInstallProc.running) return
    if (root.voicePhase === "recording") root.cancelVoice()
    else if (root.voicePhase !== "idle") return
    root.errorText = ""
    root.statusText = ""
    root.speechLangMenuOpen = false
    root.voiceInstalling = true
    root.expanded = true
    voiceInstallProc.command = [root.voiceHelperPath(), "install", root.speechLang]
    voiceInstallProc.running = true
  }

  function handleVoiceInstallReply(raw) {
    root.voiceInstalling = false
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }
    if (data && data.ok === true) {
      root.voiceModelMissing = false
      root.errorText = ""
      root.statusText = strings.t("voice.installed")
      return
    }
    root.voiceModelMissing = true
    root.errorText = root.voiceErrorText(data && data.error)
    root.expanded = true
  }

  function startVoice() {
    if (root.voiceInstalling || root.voicePhase !== "idle" || voiceProc.running) return
    root.errorText = ""
    root.speechLangMenuOpen = false
    root.voiceOp = "start"
    root.voicePhase = "starting"
    voiceProc.command = [root.voiceHelperPath(), "start", root.speechLang]
    voiceProc.running = true
  }

  function stopVoice() {
    if (root.voicePhase !== "recording" || voiceProc.running) return
    root.voiceOp = "stop"
    root.voicePhase = "stopping"
    voiceProc.command = [root.voiceHelperPath(), "stop"]
    voiceProc.running = true
  }

  function cancelVoice() {
    if (root.voicePhase === "idle" && !voiceProc.running) return
    root.voicePhase = "idle"
    root.voiceOp = ""
    root.pendingVoiceText = ""
    if (voiceProc.running) voiceProc.running = false
    voiceCancelProc.running = true
  }

  function handleVoiceReply(raw) {
    var op = root.voiceOp
    root.voiceOp = ""
    if (root.voicePhase === "idle") return
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }
    if (op === "start") {
      if (data && data.ok === true) {
        root.voicePhase = "recording"
        return
      }
      root.voicePhase = "idle"
      root.voiceModelMissing = !!(data && data.error === "model")
      root.errorText = root.voiceModelMissing ? "" : root.voiceErrorText(data && data.error)
      root.expanded = true
      return
    }
    if (op === "stop") {
      root.voicePhase = "idle"
      if (data && data.ok === true && data.text) {
        root.pendingVoiceText = String(data.text).slice(0, 4000)
        root.voiceApplySeq += 1
        return
      }
      root.errorText = root.voiceErrorText(data && data.error)
      root.expanded = true
    }
  }

  function open() {
    root.today = new Date()
    root.selectedDay = root.todayKey
    root.viewYear = today.getFullYear()
    root.viewMonth = today.getMonth()
    root.expanded = false
    root.composeHelpOpen = false
    root.speechLangMenuOpen = false
    root.calendarVisible = false
    root.statusText = ""
    root.errorText = ""
    root.voiceModelMissing = false
    root.controller.show()
    root.enqueue({ op: "settings-cache" })
    root.enqueue({ op: "status" })
  }

  function close() {
    root.cancelVoice()
    root.expanded = false
    root.composeHelpOpen = false
    root.speechLangMenuOpen = false
    root.calendarVisible = false
    root.controller.hide()
  }

  function cssColor(value) {
    var s = String(value || "")
    if (s.length === 9 && s.charAt(0) === "#") return "#" + s.slice(3)
    return s
  }

  function enqueue(req) {
    var next = jobQueue.slice()
    next.push(req)
    jobQueue = next
    pump()
  }

  function pump() {
    if (mcpProc.running || jobQueue.length === 0) return
    var next = jobQueue.slice()
    var job = next.shift()
    jobQueue = next
    currentOp = String(job.op || "")
    pendingPayload = JSON.stringify(job)
    busy = true
    mcpProc.running = true
  }

  function handleReply(raw) {
    var data = null
    try { data = JSON.parse(String(raw || "").trim()) } catch (e) { data = null }
    busy = jobQueue.length > 0
    if (!data || data.ok !== true) {
      errorText = strings.t(currentOp === "list" || currentOp === "status" || currentOp === "whoami"
        ? "desk.error" : "status.failed")
      if (currentOp === "status") hasToken = false
      pump()
      return
    }
    errorText = ""
    if (currentOp === "status") {
      hasToken = data.hasToken === true
      noticeDismissedDay = Model.validDayKey(data.noticeDismissedDay)
      if (!hasToken) expanded = true
      else enqueue({ op: "whoami" })
      if (hasToken) enqueue({ op: "settings" })
      if (hasToken) enqueue({ op: "list" })
    } else if (currentOp === "whoami" || currentOp === "save-token") {
      hasToken = true
      handle = Model.neutralizeMarkup(String(data.handle || ""))
      if (currentOp === "save-token") {
        statusText = strings.t("status.saved").arg(handle || "Ailiak")
        enqueue({ op: "settings" })
        enqueue({ op: "list" })
      }
    } else if (currentOp === "settings" || currentOp === "settings-cache" || currentOp === "set-speech-active") {
      if (data.speech) root.applySpeechSettings(data.speech)
    } else if (currentOp === "list") {
      allTasks = Model.sanitizeTasks(data.tasks)
    } else if (currentOp === "create") {
      statusText = strings.t("status.created")
      enqueue({ op: "list" })
    } else if (currentOp === "done") {
      enqueue({ op: "list" })
    } else if (currentOp === "bring" || currentOp === "park" || currentOp === "clean") {
      if (currentOp === "bring") statusText = strings.t("status.brought")
      else if (currentOp === "park") statusText = strings.t("status.parked")
      else statusText = strings.t("status.cleaned")
      noticeDismissedDay = todayKey
      enqueue({ op: "dismiss-notice", day: todayKey })
      enqueue({ op: "list" })
    } else if (currentOp === "dismiss-notice") {
      noticeDismissedDay = Model.validDayKey(data.noticeDismissedDay) || todayKey
    }
    pump()
  }

  function submitCompose(raw) {
    if (!hasToken) {
      expanded = true
      return
    }
    var parsed = Compose.parseComposeCommands(raw, todayKey)
    if (parsed.draft) {
      errorText = strings.t("status.failed")
      return
    }
    if (!parsed.text && !parsed.title) return
    var forDate = parsed.forDate || selectedDay || todayKey
    enqueue({
      op: "create",
      text: parsed.text,
      title: parsed.title,
      detail: parsed.detail,
      forDate: forDate,
      estimateSeconds: parsed.estimateSeconds,
      spentSeconds: parsed.spentSeconds,
      done: parsed.done
    })
  }

  function saveToken(raw) {
    enqueue({ op: "save-token", token: String(raw || "").trim() })
  }

  function markDone(id) {
    if (!id) return
    enqueue({ op: "done", id: String(id) })
  }

  function dismissNotice() {
    noticeDismissedDay = todayKey
    enqueue({ op: "dismiss-notice", day: todayKey })
  }

  function bringNotice() {
    if (root.busy || !root.showNotice) return
    enqueue({ op: "bring", ids: Model.noticeIds(allTasks, todayKey), forDate: todayKey })
  }

  function parkNotice() {
    if (root.busy || !root.showNotice) return
    enqueue({ op: "park", ids: Model.noticeIds(allTasks, todayKey) })
  }

  function cleanNotice() {
    if (root.busy || !root.showNotice) return
    enqueue({ op: "clean", ids: Model.noticeIds(allTasks, todayKey) })
  }

  function reviewInStudio() {
    Qt.openUrlExternally("https://ailiak.com/studio/day?day=" + todayKey)
  }

  function pickDay(key) {
    var day = Model.validDayKey(key)
    if (!day) return
    selectedDay = day
  }

  function moveMonth(delta) {
    var next = Model.stepMonth(viewYear, viewMonth, delta)
    viewYear = next.year
    viewMonth = next.month
  }

  Process {
    id: mcpProc
    command: [root.helperPath()]
    stdinEnabled: true
    stdout: StdioCollector { id: mcpOut; waitForEnd: true }
    stderr: StdioCollector { id: mcpErr; waitForEnd: true }
    onStarted: {
      if (stdinEnabled) {
        write(root.pendingPayload)
        root.pendingPayload = ""
        stdinEnabled = false
      }
    }
    onExited: function(exitCode) {
      stdinEnabled = true
      root.handleReply(mcpOut.text)
    }
  }

  Process {
    id: voiceProc
    stdout: StdioCollector { id: voiceOut; waitForEnd: true }
    stderr: StdioCollector { id: voiceErr; waitForEnd: true }
    onExited: function(exitCode) {
      root.handleVoiceReply(voiceOut.text)
    }
  }

  Process {
    id: voiceCancelProc
    command: [root.voiceHelperPath(), "cancel"]
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
  }

  property string voiceLangOp: ""

  Process {
    id: voiceLangProc
    stdout: StdioCollector { id: voiceLangOut; waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      root.handleVoiceLangReply(voiceLangOut.text)
    }
  }

  Process {
    id: voiceReadyProc
    stdout: StdioCollector { id: voiceReadyOut; waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      root.handleVoiceReadyReply(voiceReadyOut.text)
    }
  }

  Process {
    id: voiceInstallProc
    stdout: StdioCollector { id: voiceInstallOut; waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      root.handleVoiceInstallReply(voiceInstallOut.text)
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(480))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Item {
      id: contentRoot
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      implicitWidth: Style.space(480)
      focus: true

      function insertCompose(snippet) {
        var piece = String(snippet || "")
        if (!piece) return
        var before = composeArea.text.slice(0, composeArea.cursorPosition)
        var after = composeArea.text.slice(composeArea.cursorPosition)
        var gap = before.length > 0 && !/\s$/.test(before) ? " " : ""
        composeArea.text = before + gap + piece + after
        composeArea.cursorPosition = before.length + gap.length + piece.length
        composeArea.forceActiveFocus()
        root.expanded = true
      }

      function focusCompose() {
        composeArea.forceActiveFocus()
        root.expanded = true
      }

      property string dictationPrefix: ""
      property string dictationSuffix: ""
      readonly property int voiceTick: root.voiceApplySeq

      function captureDictationRange() {
        var focused = composeArea.activeFocus
        var start = focused ? composeArea.selectionStart : composeArea.text.length
        var end = focused ? composeArea.selectionEnd : start
        dictationPrefix = composeArea.text.slice(0, start)
        dictationSuffix = composeArea.text.slice(end)
      }

      function applyDictation(spoken) {
        var rewritten = Voice.rewriteVoiceCompose(String(spoken || ""), root.todayKey, root.speechLang)
        if (!rewritten) return
        var needLead = dictationPrefix.length > 0
          && !/\s$/.test(dictationPrefix)
          && !/^\s/.test(rewritten)
        var piece = needLead ? " " + rewritten : rewritten
        composeArea.text = dictationPrefix + piece + dictationSuffix
        composeArea.cursorPosition = dictationPrefix.length + piece.length
        composeArea.forceActiveFocus()
        root.expanded = true
      }

      function toggleVoice() {
        root.speechLangMenuOpen = false
        if (root.voiceInstalling) return
        if (root.voicePhase === "recording") {
          root.stopVoice()
          return
        }
        if (root.voicePhase !== "idle") return
        captureDictationRange()
        focusCompose()
        root.startVoice()
      }

      readonly property bool canCompose: String(composeArea.text || "").trim().length > 0

      function submitComposeField() {
        if (!canCompose) return
        var raw = composeArea.text
        composeArea.text = ""
        root.submitCompose(raw)
      }

      function handlePanelKey(event) {
        if (tokenField.activeFocus) return false
        var mods = event.modifiers
        if (event.key === Qt.Key_L && (mods & Qt.AltModifier)
            && !(mods & (Qt.ControlModifier | Qt.MetaModifier | Qt.ShiftModifier))) {
          if (!event.isAutoRepeat) root.cycleSpeechLang()
          event.accepted = true
          return true
        }
        if (composeArea.activeFocus) return false
        if (event.key === Qt.Key_Space && mods === Qt.NoModifier) {
          if (!event.isAutoRepeat) contentRoot.toggleVoice()
          event.accepted = true
          return true
        }
        if (event.key === Qt.Key_Slash && mods === Qt.NoModifier) {
          if (!event.isAutoRepeat) contentRoot.focusCompose()
          event.accepted = true
          return true
        }
        return false
      }

      onVoiceTickChanged: {
        if (!root.pendingVoiceText) return
        applyDictation(root.pendingVoiceText)
        root.pendingVoiceText = ""
      }

      Keys.onEscapePressed: {
        if (root.speechLangMenuOpen) {
          root.speechLangMenuOpen = false
          return
        }
        root.close()
      }

      Keys.onPressed: function(event) {
        contentRoot.handlePanelKey(event)
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(8)

        FontMetrics {
          id: composeMetrics
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Rectangle {
          id: composePlate
          width: parent.width
          radius: Style.cornerRadius
          color: Style.controlFill(composeArea.activeFocus, composeHover.hovered, Commons.Color.popups.text, Commons.Color.accent)
          readonly property real pad: Style.space(12)
          readonly property real line: Math.max(composeMetrics.lineSpacing, composeMetrics.height, Style.font.body + 4)
          readonly property real oneRow: Math.max(Style.space(36), line + pad)
          readonly property real threeRows: line * 3 + pad
          implicitHeight: composeArea.activeFocus
            ? Math.max(threeRows, composeArea.contentHeight + pad)
            : oneRow
          Behavior on implicitHeight {
            NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }

          HoverHandler { id: composeHover }
          PanelToolTip {
            visible: composeHover.hovered && !composeArea.activeFocus
            text: strings.t("tip.compose")
          }

          Text {
            id: composeHighlight
            anchors.fill: composeArea
            leftPadding: composeArea.leftPadding
            rightPadding: composeArea.rightPadding
            topPadding: composeArea.topPadding
            bottomPadding: composeArea.bottomPadding
            textFormat: Text.RichText
            text: Compose.highlightComposeHtml(composeArea.text, root.cssColor(Commons.Color.accent))
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
            clip: true
          }

          TextArea {
            id: composeArea
            anchors.fill: parent
            anchors.margins: Style.space(8)
            leftPadding: 0
            rightPadding: 0
            topPadding: 0
            bottomPadding: 0
            wrapMode: TextEdit.Wrap
            placeholderText: strings.t("placeholder")
            color: "transparent"
            selectedTextColor: Commons.Color.popups.text
            selectionColor: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.35)
            placeholderTextColor: Qt.darker(Commons.Color.popups.text, 1.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            background: Item {}
            selectByMouse: true
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                root.close()
                event.accepted = true
              } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                         && (event.modifiers & Qt.ControlModifier)) {
                contentRoot.submitComposeField()
                event.accepted = true
              } else {
                contentRoot.handlePanelKey(event)
              }
            }
            onActiveFocusChanged: {
              if (activeFocus) root.expanded = true
            }
          }
        }

        Column {
          id: composeHelp
          width: parent.width
          spacing: Style.space(6)

          Item {
            id: composeBar
            width: parent.width
            implicitHeight: Math.max(helpButton.height, composeActions.height, helpChips.implicitHeight)

            Item {
              id: helpButton
              width: Style.space(22)
              height: Math.max(Style.space(22), helpChips.implicitHeight)
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("help.tip")

              PlainText {
                anchors.centerIn: parent
                text: "󰘥"
                font.pixelSize: Style.font.body
                color: helpHover.hovered || root.composeHelpOpen
                  ? Commons.Color.accent
                  : Qt.darker(Commons.Color.popups.text, 1.45)
              }
              HoverHandler { id: helpHover }
              PanelToolTip {
                visible: helpHover.hovered
                text: strings.t("tip.help")
              }
              TapHandler {
                onTapped: root.composeHelpOpen = !root.composeHelpOpen
              }
            }

            Flow {
              id: helpChips
              anchors.left: helpButton.right
              anchors.leftMargin: Style.space(6)
              anchors.right: composeActions.left
              anchors.rightMargin: Style.space(6)
              spacing: Style.space(4)

              Repeater {
                model: root.commonComposeChips
                delegate: Rectangle {
                  required property var modelData
                  radius: height / 2
                  color: chipHover.hovered
                    ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                    : Style.controlFill(false, false, Commons.Color.popups.text, Commons.Color.accent)
                  implicitWidth: chipLabel.implicitWidth + Style.space(10)
                  implicitHeight: Math.max(Style.space(18), chipLabel.implicitHeight + Style.space(4))

                  HoverHandler { id: chipHover }
                  PanelToolTip {
                    visible: chipHover.hovered
                    text: strings.t("tip." + modelData.helpKey)
                  }
                  TapHandler { onTapped: contentRoot.insertCompose(modelData.insert) }

                  PlainText {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    font.bold: true
                    font.pixelSize: Style.font.caption
                    color: Commons.Color.accent
                  }
                }
              }

            }

            Row {
              id: composeActions
              anchors.right: parent.right
              anchors.top: parent.top
              spacing: Style.space(6)

              Rectangle {
                id: micCluster
                readonly property color line: Qt.rgba(
                  Commons.Color.popups.text.r,
                  Commons.Color.popups.text.g,
                  Commons.Color.popups.text.b,
                  0.22)
                height: Style.space(24)
                width: micRow.implicitWidth
                radius: height / 2
                color: "transparent"
                border.width: 1
                border.color: micCluster.line

                Row {
                  id: micRow
                  anchors.fill: parent
                  anchors.margins: 1

                  Item {
                    id: micButton
                    width: Style.space(30)
                    height: parent.height
                    Accessible.role: Accessible.Button
                    Accessible.name: strings.t("voice.tip").arg(root.speechLangLabel)

                    PlainText {
                      anchors.centerIn: parent
                      text: "󰍬"
                      font.pixelSize: Style.font.body
                      color: root.voicePhase === "recording" || root.voicePhase === "stopping"
                        ? Commons.Color.urgent
                        : (micHover.hovered ? Commons.Color.accent : Qt.darker(Commons.Color.popups.text, 1.45))
                    }
                    HoverHandler { id: micHover }
                    PanelToolTip {
                      visible: micHover.hovered
                      text: root.voicePhase === "recording" || root.voicePhase === "stopping"
                        ? strings.t("tip.stop")
                        : strings.t("tip.dictate")
                    }
                    TapHandler { onTapped: contentRoot.toggleVoice() }
                  }

                  Rectangle {
                    width: 1
                    height: parent.height
                    color: micCluster.line
                  }

                  Item {
                    id: langButton
                    width: Math.max(Style.space(32), langMetrics.advanceWidth(root.speechLangCode) + Style.space(16))
                    height: parent.height
                    Accessible.role: Accessible.Button
                    Accessible.name: strings.t("voice.lang.tip").arg(root.speechLangLabel)

                    FontMetrics {
                      id: langMetrics
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }

                    PlainText {
                      id: langCode
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.leftMargin: Style.space(3)
                      anchors.rightMargin: Style.space(5)
                      anchors.verticalCenter: parent.verticalCenter
                      height: parent.height
                      text: root.speechLangCode
                      font.bold: true
                      font.pixelSize: Style.font.caption
                      wrapMode: Text.NoWrap
                      lineHeight: 1
                      horizontalAlignment: Text.AlignHCenter
                      verticalAlignment: Text.AlignVCenter
                      // Line-box centering leaves capitals high, because the box
                      // keeps room for descenders. Shift down to the figure height.
                      anchors.verticalCenterOffset: (langMetrics.descent - langMetrics.ascent
                        + langMetrics.tightBoundingRect(root.speechLangCode).height) / 2
                      color: root.speechLangMenuOpen || langHover.hovered
                        ? Commons.Color.accent
                        : Qt.darker(Commons.Color.popups.text, 1.2)
                    }
                    HoverHandler { id: langHover }
                    PanelToolTip {
                      visible: langHover.hovered
                      text: strings.t("tip.lang")
                    }
                    TapHandler {
                      onTapped: {
                        if (root.voicePhase === "starting" || root.voicePhase === "stopping") return
                        root.speechLangMenuOpen = !root.speechLangMenuOpen
                      }
                    }
                  }
                }
              }

              Rectangle {
                id: addButton
                height: micCluster.height
                width: addMetrics.advanceWidth(strings.t("compose.add")) + Style.space(18)
                radius: height / 2
                color: Commons.Color.accent
                opacity: contentRoot.canCompose ? 1 : 0.45
                Accessible.role: Accessible.Button
                Accessible.name: strings.t("compose.add")

                FontMetrics {
                  id: addMetrics
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                PlainText {
                  id: addLabel
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  height: parent.height
                  text: strings.t("compose.add")
                  font.bold: true
                  font.pixelSize: Style.font.caption
                  wrapMode: Text.NoWrap
                  lineHeight: 1
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  anchors.verticalCenterOffset: (addMetrics.descent - addMetrics.ascent
                    + addMetrics.tightBoundingRect(strings.t("compose.add")).height) / 2
                  color: Commons.Color.background
                }
                HoverHandler { id: addHover }
                PanelToolTip {
                  visible: addHover.hovered
                  text: strings.t("tip.add")
                }
                TapHandler {
                  enabled: contentRoot.canCompose
                  onTapped: contentRoot.submitComposeField()
                }
              }
            }
          }

          Item {
            width: parent.width
            visible: root.deskTags.hashtags.length > 0 || root.deskTags.groups.length > 0
            implicitHeight: helpTags.implicitHeight

            Flow {
              id: helpTags
              anchors.left: parent.left
              anchors.leftMargin: helpButton.width + Style.space(6)
              anchors.right: parent.right
              spacing: Style.space(4)

              Repeater {
                model: root.deskTags.hashtags.concat(root.deskTags.groups)
                delegate: Rectangle {
                  required property string modelData
                  radius: height / 2
                  color: tagHover.hovered
                    ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                    : "transparent"
                  border.width: 1
                  border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.35)
                  implicitWidth: tagLabel.implicitWidth + Style.space(10)
                  implicitHeight: Math.max(Style.space(18), tagLabel.implicitHeight + Style.space(4))

                  HoverHandler { id: tagHover }
                  PanelToolTip {
                    visible: tagHover.hovered
                    text: strings.t("tip.insert")
                  }
                  TapHandler {
                    onTapped: contentRoot.insertCompose(modelData.charAt(0) === "#" || modelData.charAt(0) === "+" || modelData.charAt(0) === "-"
                      ? modelData + " "
                      : "#" + modelData + " ")
                  }

                  PlainText {
                    id: tagLabel
                    anchors.centerIn: parent
                    text: modelData
                    font.pixelSize: Style.font.caption
                    color: Commons.Color.accent
                  }
                }
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)
            visible: root.composeHelpOpen
            opacity: root.composeHelpOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

            PlainText {
              width: parent.width
              text: strings.t("help.commands")
              font.bold: true
              font.pixelSize: Style.font.caption
            }

            Repeater {
              model: root.helpComposeCommands
              delegate: Item {
                required property var modelData
                width: parent.width
                implicitHeight: Math.max(helpCmd.implicitHeight, helpDesc.implicitHeight)

                PlainText {
                  id: helpCmd
                  anchors.left: parent.left
                  anchors.top: parent.top
                  text: modelData.label
                  font.bold: true
                  font.pixelSize: Style.font.caption
                  color: Commons.Color.accent
                }
                PlainText {
                  id: helpDesc
                  anchors.left: helpCmd.right
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.leftMargin: Style.space(8)
                  text: strings.t(modelData.helpKey)
                  font.pixelSize: Style.font.caption
                  color: Qt.darker(Commons.Color.popups.text, 1.3)
                }

                HoverHandler { id: helpCmdHover }
                PanelToolTip {
                  visible: helpCmdHover.hovered
                  text: strings.t("tip." + modelData.helpKey)
                }
                TapHandler { onTapped: contentRoot.insertCompose(modelData.insert) }
              }
            }

            PlainText {
              width: parent.width
              text: strings.t("help.hashtags")
              font.bold: true
              font.pixelSize: Style.font.caption
            }
            PlainText {
              width: parent.width
              text: strings.t("help.hashtags.body")
              font.pixelSize: Style.font.caption
              color: Qt.darker(Commons.Color.popups.text, 1.3)
            }

            PlainText {
              width: parent.width
              text: strings.t("help.voice")
              font.bold: true
              font.pixelSize: Style.font.caption
            }
            PlainText {
              width: parent.width
              text: root.voiceHelpBody
              font.pixelSize: Style.font.caption
              color: Qt.darker(Commons.Color.popups.text, 1.3)
            }

            Flow {
              width: parent.width
              spacing: Style.space(4)
              visible: root.deskTags.hashtags.length > 0 || root.deskTags.groups.length > 0

              Repeater {
                model: root.deskTags.hashtags.concat(root.deskTags.groups)
                delegate: Rectangle {
                  required property string modelData
                  radius: height / 2
                  color: knownTagHover.hovered
                    ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                    : "transparent"
                  border.width: 1
                  border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.35)
                  implicitWidth: knownTagLabel.implicitWidth + Style.space(10)
                  implicitHeight: Math.max(Style.space(18), knownTagLabel.implicitHeight + Style.space(4))

                  HoverHandler { id: knownTagHover }
                  PanelToolTip {
                    visible: knownTagHover.hovered
                    text: strings.t("tip.insert")
                  }
                  TapHandler { onTapped: contentRoot.insertCompose(modelData + " ") }

                  PlainText {
                    id: knownTagLabel
                    anchors.centerIn: parent
                    text: modelData
                    font.pixelSize: Style.font.caption
                    color: Commons.Color.accent
                  }
                }
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            PlainText {
              id: voiceHint
              width: parent.width
              text: root.voiceInstalling
                ? strings.t("voice.installing")
                : (root.voicePhase === "recording"
                  ? strings.t("voice.listening")
                  : (root.voicePhase === "starting" || root.voicePhase === "stopping"
                    ? strings.t("voice.working")
                    : root.voiceHelpText))
              font.pixelSize: Style.font.caption
              color: Qt.darker(Commons.Color.popups.text, 1.3)
            }

            Column {
              width: parent.width
              spacing: Style.space(2)
              visible: root.speechLangMenuOpen

              Repeater {
                model: root.speechLangChoices
                delegate: Rectangle {
                  required property var modelData
                  width: parent.width
                  radius: Style.cornerRadius
                  color: modelData.id === root.speechLang || langOptionHover.hovered
                    ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                    : "transparent"
                  implicitHeight: Math.max(Style.space(22), langOptionLabel.implicitHeight + Style.space(6))

                  HoverHandler { id: langOptionHover }
                  TapHandler { onTapped: root.pickSpeechLang(modelData.id) }

                  PlainText {
                    id: langOptionCode
                    anchors.left: parent.left
                    anchors.leftMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.code
                    font.bold: true
                    font.pixelSize: Style.font.caption
                    color: Commons.Color.accent
                  }
                  PlainText {
                    id: langOptionLabel
                    anchors.left: langOptionCode.right
                    anchors.leftMargin: Style.space(8)
                    anchors.right: parent.right
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    font.pixelSize: Style.font.caption
                    color: modelData.id === root.speechLang
                      ? Commons.Color.accent
                      : Commons.Color.popups.text
                  }
                }
              }
            }
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(8)
          visible: root.expanded
          opacity: root.expanded ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

          PlainText {
            width: parent.width
            visible: root.errorText !== ""
            text: root.errorText
            color: Commons.Color.urgent
            font.pixelSize: Style.font.caption
          }

          Column {
            width: parent.width
            spacing: Style.space(4)
            visible: root.voiceModelMissing && !root.voiceInstalling

            PlainText {
              width: parent.width
              text: strings.t("voice.error.model")
              color: Commons.Color.urgent
              font.pixelSize: Style.font.caption
            }

            Item {
              width: parent.width
              implicitHeight: Math.max(Style.space(22), installCommand.implicitHeight)
              Accessible.role: Accessible.Button
              Accessible.name: strings.t("voice.install")

              PlainText {
                id: installCommand
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("voice.install")
                font.bold: true
                font.pixelSize: Style.font.caption
                color: Commons.Color.accent
              }
              HoverHandler { id: installHover }
              PanelToolTip {
                visible: installHover.hovered
                text: strings.t("tip.install")
              }
              TapHandler { onTapped: root.installVoiceLang() }
            }
          }

          PlainText {
            width: parent.width
            visible: root.statusText !== "" && root.errorText === ""
            text: root.statusText
            color: Commons.Color.accent
            font.pixelSize: Style.font.caption
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: !root.hasToken

            PlainText {
              width: parent.width
              text: strings.t("token.needed")
              font.bold: true
            }
            PlainText {
              width: parent.width
              text: strings.t("token.help")
              font.pixelSize: Style.font.caption
            }
            TextField {
              id: tokenField
              width: parent.width
              placeholderText: strings.t("token.placeholder")
              echoMode: TextInput.Password
              onAccepted: root.saveToken(text)
            }
            Button {
              text: strings.t("token.save")
              onClicked: root.saveToken(tokenField.text)
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)
            visible: root.hasToken

            Rectangle {
              id: noticeCard
              width: parent.width
              visible: root.showNotice
              radius: Style.cornerRadius
              color: Style.controlFill(false, false, Commons.Color.popups.text, Commons.Color.accent)
              implicitHeight: noticeColumn.implicitHeight + Style.space(16)

              Column {
                id: noticeColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(8)
                spacing: Style.space(6)

                Item {
                  width: parent.width
                  height: Math.max(noticeTitle.implicitHeight + noticeLeadText.implicitHeight, Style.space(28))

                  PlainText {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    text: "\u{F009A}"
                    font.pixelSize: Style.font.body
                    color: Commons.Color.accent
                  }

                  Column {
                    anchors.left: parent.left
                    anchors.right: noticeDismiss.left
                    anchors.leftMargin: Style.space(22)
                    anchors.rightMargin: Style.space(6)
                    spacing: Style.space(2)

                    PlainText {
                      id: noticeTitle
                      width: parent.width
                      text: strings.t("notice.title")
                      font.bold: true
                    }
                    PlainText {
                      id: noticeLeadText
                      width: parent.width
                      text: root.noticeLead
                      font.pixelSize: Style.font.caption
                      color: Qt.darker(Commons.Color.popups.text, 1.35)
                    }
                  }

                  Button {
                    id: noticeDismiss
                    anchors.right: parent.right
                    anchors.top: parent.top
                    text: "×"
                    tooltipText: strings.t("notice.dismiss")
                    onClicked: root.dismissNotice()
                  }
                }

                Flow {
                  width: parent.width
                  spacing: Style.space(6)

                  Button {
                    text: strings.t("notice.bring")
                    background: Commons.Color.accent
                    foreground: Commons.Color.background
                    onClicked: root.bringNotice()
                  }
                  Button {
                    text: strings.t("notice.park")
                    bordered: true
                    onClicked: root.parkNotice()
                  }
                  Button {
                    text: strings.t("notice.clean")
                    bordered: true
                    onClicked: root.cleanNotice()
                  }
                  Button {
                    text: strings.t("notice.studio")
                    foreground: Commons.Color.accent
                    onClicked: root.reviewInStudio()
                  }
                }
              }
            }

            PlainText {
              width: parent.width
              text: root.selectedDay === root.todayKey
                ? strings.t("desk.today")
                : root.selectedDay
              font.bold: true
              font.pixelSize: Style.font.subtitle
            }

            PlainText {
              width: parent.width
              visible: root.busy && root.dayTasks.length === 0
              text: strings.t("desk.loading")
              font.pixelSize: Style.font.caption
            }

            PlainText {
              width: parent.width
              visible: !root.busy && root.dayTasks.length === 0
              text: strings.t("desk.empty")
              font.pixelSize: Style.font.caption
            }

            Repeater {
              model: root.dayTasks
              delegate: Rectangle {
                required property var modelData
                width: parent.width
                radius: Style.cornerRadius
                color: rowHover.hovered
                  ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                  : "transparent"
                implicitHeight: Math.max(Style.space(28), rowLabel.implicitHeight + Style.space(10))

                HoverHandler { id: rowHover }
                PanelToolTip {
                  visible: rowHover.hovered
                  text: strings.t("tip.done")
                }
                TapHandler {
                  onTapped: root.markDone(modelData.id)
                }

                PlainText {
                  id: rowLabel
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  text: Model.displayLabel(modelData)
                  elide: Text.ElideRight
                  wrapMode: Text.NoWrap
                  maximumLineCount: 1
                }
              }
            }

            Item { width: 1; height: Style.space(6) }

            Button {
              width: parent.width
              text: root.calendarVisible ? strings.t("calendar.hide") : strings.t("calendar.show")
              bordered: true
              onClicked: root.calendarVisible = !root.calendarVisible
            }

            Column {
              width: parent.width
              spacing: Style.space(4)
              visible: root.calendarVisible

              Item {
                width: parent.width
                height: Style.space(28)

                Button {
                  id: prevMonth
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  text: "‹"
                  tooltipText: strings.t("calendar.prev")
                  onClicked: root.moveMonth(-1)
                }
                PlainText {
                  anchors.centerIn: parent
                  horizontalAlignment: Text.AlignHCenter
                  text: root.monthYearLabel
                  font.bold: true
                }
                Button {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  text: "›"
                  tooltipText: strings.t("calendar.next")
                  onClicked: root.moveMonth(1)
                }
              }

              Grid {
                width: parent.width
                columns: 7
                rowSpacing: Style.space(2)
                columnSpacing: Style.space(2)

                Repeater {
                  model: Model.weekdayOrder(root.weekStart)
                  delegate: PlainText {
                    required property int modelData
                    width: Math.floor(parent.width / 7)
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Style.font.caption
                    text: root.labelLocale.dayName(modelData, Locale.NarrowFormat)
                  }
                }
              }

              Repeater {
                model: root.weeks
                delegate: Row {
                  required property var modelData
                  width: parent.width
                  Repeater {
                    model: modelData
                    delegate: Item {
                      required property var modelData
                      width: Math.floor(parent.width / 7)
                      height: Style.space(26)

                      Rectangle {
                        anchors.centerIn: parent
                        width: Style.space(22)
                        height: Style.space(22)
                        radius: width / 2
                        color: modelData.key === root.selectedDay
                          ? Commons.Color.accent
                          : (dayHover.hovered
                            ? Style.controlFill(false, true, Commons.Color.popups.text, Commons.Color.accent)
                            : "transparent")
                      }

                      PlainText {
                        anchors.centerIn: parent
                        text: String(modelData.day)
                        font.pixelSize: Style.font.caption
                        color: modelData.key === root.selectedDay
                          ? Commons.Color.popups.background
                          : (modelData.inMonth ? Commons.Color.popups.text : Qt.darker(Commons.Color.popups.text, 1.8))
                        font.bold: modelData.today
                      }

                      Rectangle {
                        visible: !!root.dayMarks[modelData.key]
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: Style.space(4)
                        height: Style.space(4)
                        radius: width / 2
                        color: Commons.Color.accent
                      }

                      HoverHandler { id: dayHover }
                      PanelToolTip {
                        visible: dayHover.hovered
                        text: strings.t("tip.day")
                      }
                      TapHandler { onTapped: root.pickDay(modelData.key) }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
