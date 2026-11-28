pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Ui as Ui

Scope {
  id: root
  property var shell: null
  property bool shown: true
  property bool quickOpen: false
  property string quickDraft: ""
  property bool ready: false
  property bool failed: false
  property string feedbackKey: ""
  property string pendingFeedbackKey: ""
  property string dataPath: Quickshell.env("HOME") + "/.local/state/omarchy/desktop-notes.json"
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  ListModel { id: entries }
  component ActionItem: MenuItem {
    id: action
    font.family: Commons.Style.font.family
    font.pixelSize: Commons.Style.font.body
    implicitHeight: Commons.Style.spacing.popupRowHeight
    contentItem: Text {
      text: action.text
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font: action.font
      verticalAlignment: Text.AlignVCenter
      leftPadding: Commons.Style.spacing.controlPaddingX
      rightPadding: Commons.Style.spacing.controlPaddingX
    }
    background: Rectangle {
      color: action.highlighted ? Commons.Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent) : "transparent"
      radius: Commons.Style.cornerRadius
    }
  }

  function load(raw) {
    try {
      const data = JSON.parse(raw)
      if (!Array.isArray(data) || data.length > 1000) throw new Error("Invalid data")
      for (let i = 0; i < data.length; ++i) {
        const item = data[i]
        if (!item || (item.kind !== "note" && item.kind !== "task") || typeof item.text !== "string" || item.text.length > 20000 || typeof item.done !== "boolean") throw new Error("Invalid entry")
      }
      entries.clear()
      for (let i = 0; i < data.length; ++i) entries.append({kind: data[i].kind, text: data[i].text, done: data[i].done, editing: false})
      ready = true
    } catch (error) { failed = true; console.warn("Desktop Notes: invalid data", error) }
  }
  function showFeedback(key) {
    feedbackKey = key
    feedbackTimer.restart()
  }
  Timer { id: feedbackTimer; interval: 2800; onTriggered: root.feedbackKey = "" }
  function save(feedback) {
    if (!ready) return
    if (feedback) pendingFeedbackKey = feedback
    let data = []
    for (let i = 0; i < entries.count; ++i) {
      const item = entries.get(i)
      data.push({kind: item.kind, text: item.text, done: item.done})
    }
    file.setText(JSON.stringify(data, null, 2) + "\n")
  }
  function add(kind) {
    if (!ready) return
    entries.append({kind: kind, text: "", done: false, editing: true})
    save()
  }
  Component {
    id: copyWorker
    Process {
      id: worker
      required property string value
      command: ["wl-copy", "--", value]
      running: true
      onExited: function(exitCode) {
        root.showFeedback(exitCode === 0 ? "copied" : "copyFailed")
        Qt.callLater(function() { worker.destroy() })
      }
    }
  }
  function copyText(value) {
    copyWorker.createObject(root, {value: value})
  }
  function removeEntry(index) {
    if (!ready || failed || index < 0 || index >= entries.count) return
    saveTimer.stop()
    entries.remove(index)
    save("deleted")
  }
  function quickSubmit(kind) {
    if (!ready || failed || !quickDraft.trim() || entries.count >= 1000) return
    entries.append({kind: kind, text: quickDraft.slice(0, 20000), done: false, editing: false})
    saveTimer.stop()
    save("added")
    quickDraft = ""
    quickOpen = false
  }
  Commons.ShellIpc {
    target: "desktopNotes"
    function toggle(): void { root.save(); root.shown = !root.shown }
    function status(): string { return root.shown ? "shown" : "hidden" }
    function quick(): void { root.quickOpen = !root.quickOpen }
    function quickStatus(): string { return root.quickOpen ? "open" : "closed" }
  }
  Ui.OverlayWindow {
    id: quickWindow
    shown: root.quickOpen
    WlrLayershell.namespace: "desktop-notes-quick-add"
    onContentRevealedChanged: if (contentRevealed) Qt.callLater(function() { quickEditor.forceActiveFocus() })
    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      MouseArea { anchors.fill: parent; onClicked: root.quickOpen = false }
    }
    Rectangle {
      anchors.centerIn: parent
      width: Math.min(480, quickWindow.width - 32)
      height: Math.min(300, quickWindow.height - 32)
      radius: Commons.Style.cornerRadius
      color: Commons.Color.popups.background
      border.color: Commons.Color.popups.border
      border.width: 1
      ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 10
        Text {
          text: strings.t("quickTitle")
          textFormat: Text.PlainText
          color: Commons.Color.popups.text
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.title
          font.bold: true
        }
        Text {
          visible: root.failed
          text: strings.t("error")
          textFormat: Text.PlainText
          color: Commons.Color.urgent
          wrapMode: Text.Wrap
          Layout.fillWidth: true
        }
        ScrollView {
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          TextArea {
            id: quickEditor
            text: root.quickDraft
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            color: Commons.Color.popups.text
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.body
            selectionColor: Commons.Style.selectionFillFor(Commons.Color.foreground, Commons.Color.accent)
            placeholderText: strings.t("placeholderNote")
            readOnly: !root.ready || root.failed
            onTextChanged: if (text !== root.quickDraft) root.quickDraft = text.slice(0, 20000)
            Keys.onPressed: event => {
              if (event.key === Qt.Key_Escape) { root.quickOpen = false; event.accepted = true }
              else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                root.quickSubmit("note"); event.accepted = true
              }
            }
          }
        }
        RowLayout {
          Layout.fillWidth: true
          Ui.Button { text: strings.t("cancel"); onClicked: root.quickOpen = false }
          Item { Layout.fillWidth: true }
          Ui.Button { text: strings.t("addTask"); enabled: root.ready && !root.failed && root.quickDraft.trim().length > 0 && entries.count < 1000; onClicked: root.quickSubmit("task") }
          Ui.Button { text: strings.t("addNote"); enabled: root.ready && !root.failed && root.quickDraft.trim().length > 0 && entries.count < 1000; onClicked: root.quickSubmit("note") }
        }
      }
    }
  }
  Variants {
    model: Quickshell.screens.length ? [Quickshell.screens[0]] : []
    PanelWindow {
      id: hint
      required property var modelData
      screen: modelData
      implicitWidth: label.implicitWidth + 24
      implicitHeight: 26
      anchors.top: true
      anchors.right: true
      margins.top: 38
      margins.right: 20
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "desktop-notes-shortcut"
      Rectangle {
        anchors.fill: parent
        radius: Commons.Style.cornerRadius
        color: Commons.Color.popups.background
        border.color: Commons.Color.popups.border
        Text {
          id: label
          anchors.centerIn: parent
          text: strings.t("shortcut")
          textFormat: Text.PlainText
          color: Commons.Color.popups.text
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.bodySmall
        }
        MouseArea { anchors.fill: parent; onClicked: { root.save(); root.shown = !root.shown } }
      }
    }
  }
  Timer { id: saveTimer; interval: 400; onTriggered: root.save() }
  FileView {
    id: file
    path: root.dataPath
    atomicWrites: true
    onLoaded: root.load(text())
    onLoadFailed: { root.failed = true; console.warn("Desktop Notes: cannot read data file") }
    onSaved: {
      if (root.pendingFeedbackKey) root.showFeedback(root.pendingFeedbackKey)
      root.pendingFeedbackKey = ""
    }
    onSaveFailed: error => {
      root.pendingFeedbackKey = ""
      root.failed = true
      root.showFeedback("saveFailed")
      console.warn("Desktop Notes: cannot save data", error)
    }
  }
  Variants {
    model: Quickshell.screens.length ? [Quickshell.screens[0]] : []
    PanelWindow {
      id: window
      required property var modelData
      screen: modelData
      visible: root.shown
      implicitWidth: Math.min(370, Math.max(260, modelData.width - 32))
      implicitHeight: Math.min(520, Math.max(240, modelData.height - 100))
      anchors.top: true
      anchors.right: true
      margins.top: 70
      margins.right: 20
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
      WlrLayershell.namespace: "local-desktop-notes"
      Rectangle {
        anchors.fill: parent
        radius: Commons.Style.cornerRadius
        color: Commons.Color.popups.background
        border.color: Commons.Color.popups.border
        border.width: 1
        ColumnLayout {
          anchors.fill: parent
          anchors.margins: Commons.Style.spacing.panelPadding
          spacing: Commons.Style.spacing.panelGap
          Text {
            text: strings.t("title")
            textFormat: Text.PlainText
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.title
            font.bold: true
            color: Commons.Color.popups.text
          }
          RowLayout {
            spacing: 8
            Ui.Button { text: strings.t("note"); enabled: root.ready && !root.failed; onClicked: list.addEntry("note") }
            Ui.Button { text: strings.t("task"); enabled: root.ready && !root.failed; onClicked: list.addEntry("task") }
            Item { Layout.fillWidth: true }
          }
          Text {
            visible: root.failed
            text: strings.t("error")
            textFormat: Text.PlainText
            color: Commons.Color.urgent
            wrapMode: Text.Wrap
            Layout.fillWidth: true
          }
          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Text {
              anchors.centerIn: parent
              visible: entries.count === 0 && root.ready
              text: strings.t("empty")
              textFormat: Text.PlainText
              color: Commons.Color.muted
            }
            ListView {
              id: list
              function addEntry(kind) {
                root.add(kind)
                Qt.callLater(function() {
                  list.positionViewAtEnd()
                  const item = list.itemAtIndex(entries.count - 1)
                  if (item) item.edit()
                })
              }
              anchors.fill: parent
              clip: true
              spacing: 8
              model: entries
              ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
              delegate: Rectangle {
                id: row
                required property int index
                required property string kind
                required property string text
                required property bool done
                required property bool editing
                function edit() {
                  copyTimer.stop()
                  entries.setProperty(row.index, "editing", true)
                  Qt.callLater(function() { editor.forceActiveFocus() })
                }
                width: list.width
                height: Math.max(48, (row.editing ? editor.implicitHeight : displayText.implicitHeight) + 12)
                radius: Commons.Style.cornerRadius
                color: noteMouse.containsMouse && !row.editing
                  ? Commons.Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent)
                  : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.07)
                Timer {
                  id: copyTimer
                  interval: Qt.application.styleHints.mouseDoubleClickInterval + 25
                  onTriggered: root.copyText(row.text)
                }
                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 6
                  anchors.rightMargin: 6
                  CheckBox {
                    visible: row.kind === "task"
                    enabled: root.ready && !root.failed
                    checked: row.done
                    onToggled: { entries.setProperty(row.index, "done", checked); root.save(checked ? "completed" : "reopened") }
                  }
                  Text {
                    id: displayText
                    visible: !row.editing
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillHeight: true
                    verticalAlignment: Text.AlignVCenter
                    text: row.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Commons.Color.popups.text
                    opacity: row.done ? 0.55 : 1
                    font.family: Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.body
                    font.strikeout: row.done
                    MouseArea {
                      id: noteMouse
                      anchors.fill: parent
                      acceptedButtons: Qt.LeftButton | Qt.RightButton
                      enabled: !row.editing && root.ready && !root.failed
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                          copyTimer.stop()
                          root.removeEntry(row.index)
                        } else copyTimer.restart()
                      }
                      onDoubleClicked: mouse => {
                        if (mouse.button === Qt.LeftButton) { copyTimer.stop(); row.edit() }
                      }
                    }
                  }
                  TextArea {
                    id: editor
                    visible: row.editing
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: row.text
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    color: Commons.Color.popups.text
                    opacity: row.done ? 0.55 : 1
                    font.family: Commons.Style.font.family
                    font.pixelSize: Commons.Style.font.body
                    selectionColor: Commons.Style.selectionFillFor(Commons.Color.foreground, Commons.Color.accent)
                    font.strikeout: row.done
                    placeholderText: row.kind === "task" ? strings.t("placeholderTask") : strings.t("placeholderNote")
                    readOnly: !root.ready || root.failed
                    onTextChanged: {
                      if (root.ready && !root.failed && text !== row.text) {
                        entries.setProperty(row.index, "text", text.slice(0, 20000))
                        saveTimer.restart()
                      }
                    }
                  }
                  Ui.Button {
                    text: "✓"
                    visible: row.editing
                    enabled: root.ready && !root.failed
                    Accessible.name: strings.t("confirm")
                    tooltipText: strings.t("confirm")
                    onClicked: {
                      saveTimer.stop()
                      entries.setProperty(row.index, "text", editor.text.slice(0, 20000))
                      root.save("saved")
                      editor.focus = false
                      entries.setProperty(row.index, "editing", false)
                    }
                  }
                  Ui.Button {
                    id: actionsButton
                    text: "⋯"
                    visible: !row.editing
                    enabled: root.ready && !root.failed
                    Accessible.name: strings.t("actions")
                    onClicked: actionsMenu.open()
                    Menu {
                      id: actionsMenu
                      font.family: Commons.Style.font.family
                      font.pixelSize: Commons.Style.font.body
                      background: Rectangle {
                        color: Commons.Color.popups.background
                        border.color: Commons.Color.popups.border
                        radius: Commons.Style.cornerRadius
                      }
                      ActionItem {
                        text: strings.t("copy")
                        onTriggered: root.copyText(row.text)
                      }
                      ActionItem {
                        text: strings.t("edit")
                        onTriggered: row.edit()
                      }
                      ActionItem {
                        text: strings.t("remove")
                        onTriggered: root.removeEntry(row.index)
                      }
                    }
                  }
                }
              }
            }
          }
          Text {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(Commons.Style.spacing.controlHeight, implicitHeight)
            verticalAlignment: Text.AlignVCenter
            text: root.feedbackKey ? strings.t(root.feedbackKey) : ""
            textFormat: Text.PlainText
            color: root.feedbackKey === "copyFailed" || root.feedbackKey === "saveFailed" ? Commons.Color.urgent : Commons.Color.accent
            font.family: Commons.Style.font.family
            font.pixelSize: Commons.Style.font.bodySmall
            elide: Text.ElideRight
            Accessible.role: Accessible.StaticText
            Accessible.name: text
          }
        }
      }
    }
  }
}
