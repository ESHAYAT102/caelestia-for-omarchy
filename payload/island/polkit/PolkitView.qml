import QtQuick
import QtQuick.Layouts
import "../../components"

// The island's password prompt (see PolkitAddon): a lock, what's being
// authorised and a cancel button over the password pill. Enter sends the
// password to the polkit agent, Esc cancels; a wrong one shakes the pill and
// turns it red.
Item {
  id: view
  required property var host
  required property var polkit
  property bool active: false
  readonly property var theme: host.theme
  readonly property var ask: polkit.ask
  readonly property bool failed: !!ask.error
  readonly property bool busy: !!ask.submitted
  readonly property color red: theme.system.red

  implicitHeight: layout.implicitHeight

  onActiveChanged: if (active) { input.text = ""; Qt.callLater(function() { input.forceActiveFocus() }) }
  onFailedChanged: if (failed) { input.text = ""; shake.restart() }
  onBusyChanged: if (busy) input.text = ""
  Keys.onEscapePressed: polkit.reply("cancel")

  SequentialAnimation {
    id: shake
    NumberAnimation { target: nudge; property: "x"; to: -9; duration: 40 }
    NumberAnimation { target: nudge; property: "x"; to: 8; duration: 70 }
    NumberAnimation { target: nudge; property: "x"; to: -5; duration: 60 }
    NumberAnimation { target: nudge; property: "x"; to: 0; duration: 50 }
    onFinished: Qt.callLater(function() { input.forceActiveFocus() })
  }

  ColumnLayout {
    id: layout
    width: parent.width
    spacing: 14
    transform: Translate { id: nudge }

    RowLayout {
      Layout.fillWidth: true
      spacing: 12

      Rectangle {
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        radius: 20
        color: view.failed ? Qt.rgba(1, 0.27, 0.23, 0.22) : Qt.rgba(view.theme.accent.r, view.theme.accent.g, view.theme.accent.b, 0.22)
        Behavior on color { MotionColorAnimation { theme: view.theme } }
        Text {
          anchors.centerIn: parent
          text: view.ask.fingerprint ? "󰈷" : "󰌾"
          color: view.failed ? view.red : view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: 20
        }
      }

      Column {
        Layout.fillWidth: true
        spacing: 1
        Text {
          width: parent.width
          text: "Authentication required"
          elide: Text.ElideRight
          color: view.theme.text
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.body + 1
          font.weight: Font.DemiBold
        }
        Text {
          width: parent.width
          text: view.ask.label || ""
          elide: Text.ElideMiddle
          color: view.theme.secondary
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.callout
        }
      }

      Rectangle {
        Layout.preferredWidth: 28
        Layout.preferredHeight: 28
        radius: 14
        color: cancelMouse.containsMouse ? view.theme.wellHover : view.theme.well
        Behavior on color { MotionColorAnimation { theme: view.theme } }
        Text {
          anchors.centerIn: parent
          text: "󰅖"
          color: view.theme.text
          font.family: view.theme.fontFamily
          font.pixelSize: 13
        }
        MouseArea {
          id: cancelMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: view.polkit.reply("cancel")
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 42
      radius: 21
      color: view.theme.well
      border.width: 1
      border.color: view.failed ? view.red : input.activeFocus ? Qt.rgba(view.theme.accent.r, view.theme.accent.g, view.theme.accent.b, 0.7) : "transparent"
      Behavior on border.color { MotionColorAnimation { theme: view.theme } }

      Text {
        anchors.centerIn: parent
        visible: !!view.ask.fingerprint
        text: "Touch the sensor, or press Enter for your password"
        color: view.theme.secondary
        font.family: view.theme.textFontFamily
        font.pixelSize: view.theme.size.callout
      }

      Item {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        visible: !view.ask.fingerprint

        TextInput {
          id: input
          anchors.fill: parent
          verticalAlignment: TextInput.AlignVCenter
          clip: true
          echoMode: view.ask.responseVisible ? TextInput.Normal : TextInput.Password
          passwordCharacter: "•"
          color: view.failed ? view.red : view.theme.text
          selectionColor: view.theme.accent
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.body + 1
          enabled: view.active && !view.busy && !view.failed
          onAccepted: if (text.length > 0) view.polkit.reply("submit", text)
          Keys.onEscapePressed: view.polkit.reply("cancel")
        }
        Text {
          anchors.fill: parent
          verticalAlignment: Text.AlignVCenter
          visible: input.text.length === 0
          text: view.failed ? "Wrong password" : view.busy ? "Checking…" : "Enter password"
          color: view.failed ? view.red : view.theme.text
          opacity: view.failed ? 1 : 0.4
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.body + 1
          elide: Text.ElideRight
        }
      }
    }
  }
}
