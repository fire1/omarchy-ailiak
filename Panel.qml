import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Compose.js" as Compose
import "Model.js" as Model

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

  readonly property var dayTasks: Model.tasksForDay(allTasks, selectedDay)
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

  function open() {
    root.today = new Date()
    root.selectedDay = root.todayKey
    root.viewYear = today.getFullYear()
    root.viewMonth = today.getMonth()
    root.expanded = false
    root.calendarVisible = false
    root.statusText = ""
    root.errorText = ""
    root.controller.show()
    root.enqueue({ op: "status" })
  }

  function close() {
    root.expanded = false
    root.calendarVisible = false
    root.controller.hide()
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
      if (hasToken) enqueue({ op: "list" })
    } else if (currentOp === "whoami" || currentOp === "save-token") {
      hasToken = true
      handle = Model.neutralizeMarkup(String(data.handle || ""))
      if (currentOp === "save-token") {
        statusText = strings.t("status.saved").arg(handle || "Ailiak")
        enqueue({ op: "list" })
      }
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

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(root.expanded ? 360 : 280))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Item {
      id: contentRoot
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      implicitWidth: Style.space(root.expanded ? 360 : 280)
      focus: true

      Keys.onEscapePressed: root.close()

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

          TextArea {
            id: composeArea
            anchors.fill: parent
            anchors.margins: Style.space(8)
            wrapMode: TextEdit.Wrap
            placeholderText: strings.t("placeholder")
            color: Commons.Color.popups.text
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
                         && !(event.modifiers & Qt.ShiftModifier)) {
                var raw = text
                text = ""
                root.submitCompose(raw)
                event.accepted = true
              }
            }
            onActiveFocusChanged: {
              if (activeFocus) root.expanded = true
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
