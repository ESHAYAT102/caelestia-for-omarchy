import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"

// Set a reminder inside the island (replaces Omarchy's separate
// "Remind in minutes..." overlay). Type minutes, optionally followed by a
// message ("30 check the oven"), then Enter: the same `omarchy-reminder
// <minutes> [message]` the overlay ran. Installed by caelestia-mode island.
ListPicker {
  id: reminder
  placeholder: "Remind in minutes…  (e.g. 30 check the oven)"
  emptyText: "Type minutes, then an optional message"
  rowHeight: 50
  visibleRows: 1
  minRows: 1

  readonly property var parsed: {
    var m = /^\s*(\d+)(?:\s+(.*))?$/.exec(query)
    if (!m) return null
    var minutes = parseInt(m[1])
    if (!(minutes > 0)) return null
    return { minutes: minutes, message: (m[2] || "").trim() }
  }
  items: parsed ? [{
    label: "Remind in " + parsed.minutes + (parsed.minutes === 1 ? " minute" : " minutes"),
    detail: parsed.message,
    minutes: parsed.minutes,
    message: parsed.message
  }] : []

  onChosen: function(entry) { set(entry) }
  Process { id: runner }
  function set(entry) {
    if (!entry) return
    host.view = "rest"
    var cmd = ["omarchy-reminder", String(entry.minutes)]
    if (entry.message) cmd.push(entry.message)
    runner.command = cmd
    runner.startDetached()
  }

  row: Component {
    Item {
      id: line
      property var entry: ({})
      property bool selected: false
      Text {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: "󰢌"
        color: reminder.host.theme.muted
        font.family: reminder.host.theme.fontFamily
        font.pixelSize: reminder.host.theme.px(18)
      }
      Column {
        anchors.left: parent.left
        anchors.leftMargin: 46
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        Text {
          width: parent.width
          text: String(line.entry.label || "")
          elide: Text.ElideRight
          color: reminder.host.theme.text
          font.family: reminder.host.theme.textFontFamily
          font.pixelSize: reminder.host.theme.size.title3
          font.weight: Font.Medium
        }
        Text {
          width: parent.width
          visible: text !== ""
          text: String(line.entry.detail || "")
          elide: Text.ElideRight
          color: reminder.host.theme.muted
          font.family: reminder.host.theme.textFontFamily
          font.pixelSize: reminder.host.theme.size.subheadline
        }
      }
    }
  }
}
