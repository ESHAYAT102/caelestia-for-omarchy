import QtQuick
import QtQuick.Layouts
import "../../components"

// ZapFast's call on the island (see ZapFastAddon): ringing, WhatsApp's green
// phone pulsing beside who's calling and Dismiss / Open; in a call, the
// length beside the same phone on the resting pill.
Item {
  id: pill
  required property var zap
  readonly property var host: zap.host
  readonly property var theme: host.theme
  readonly property color green: "#25d366"
  readonly property bool ringing: zap.phase === "ringing"

  opacity: zap.pillShown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { MotionAnimation { theme: pill.theme; pace: "fade"; curve: "fade" } }

  // Ringing: the tile and name, and the buttons under them.
  ColumnLayout {
    anchors.fill: parent
    anchors.margins: 16
    spacing: 12
    visible: pill.ringing

    RowLayout {
      Layout.fillWidth: true
      spacing: 12
      Item {
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        // Two rings spreading from the tile, as a phone ringing.
        Repeater {
          model: 2
          delegate: Rectangle {
            required property int index
            anchors.centerIn: parent
            width: 40; height: 40; radius: 20
            color: "transparent"
            border.width: 2
            border.color: pill.green
            opacity: 0
            scale: 1
            SequentialAnimation on opacity {
              running: pill.ringing && pill.visible
              loops: Animation.Infinite
              PauseAnimation { duration: index * 700 }
              NumberAnimation { from: 0.55; to: 0; duration: 1400; easing.type: Easing.OutCubic }
              PauseAnimation { duration: (1 - index) * 700 }
            }
            SequentialAnimation on scale {
              running: pill.ringing && pill.visible
              loops: Animation.Infinite
              PauseAnimation { duration: index * 700 }
              NumberAnimation { from: 1; to: 1.7; duration: 1400; easing.type: Easing.OutCubic }
              PauseAnimation { duration: (1 - index) * 700 }
            }
          }
        }
        Rectangle {
          anchors.fill: parent
          radius: width / 2
          color: pill.green
          Text {
            anchors.centerIn: parent
            text: pill.zap.video ? "󰍫" : "󰏲"
            color: "#ffffff"
            font.family: pill.theme.fontFamily
            font.pixelSize: 22
            transformOrigin: Item.Center
            SequentialAnimation on rotation {
              running: pill.ringing && pill.visible
              loops: Animation.Infinite
              NumberAnimation { to: -14; duration: 90 }
              NumberAnimation { to: 14; duration: 180 }
              NumberAnimation { to: -10; duration: 160 }
              NumberAnimation { to: 10; duration: 140 }
              NumberAnimation { to: 0; duration: 90 }
              PauseAnimation { duration: 900 }
            }
          }
        }
      }
      Column {
        Layout.fillWidth: true
        spacing: 1
        Text {
          width: parent.width
          text: pill.zap.caller || "WhatsApp"
          elide: Text.ElideRight
          color: pill.theme.text
          font.family: pill.theme.textFontFamily
          font.pixelSize: pill.theme.size.body + 1
          font.weight: Font.DemiBold
        }
        Text {
          width: parent.width
          text: "Incoming " + (pill.zap.video ? "video" : "voice") + " call · ZapFast"
          elide: Text.ElideRight
          color: pill.theme.secondary
          font.family: pill.theme.textFontFamily
          font.pixelSize: pill.theme.size.callout
        }
      }
      Text {
        text: pill.zap.timeText(pill.zap.elapsed)
        color: pill.theme.secondary
        font.family: pill.theme.textFontFamily
        font.pixelSize: pill.theme.size.callout
        font.features: { "tnum": 1 }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: 8
      Repeater {
        model: [{ label: "Dismiss", primary: false }, { label: "Open ZapFast", primary: true }]
        delegate: Rectangle {
          id: button
          required property var modelData
          Layout.fillWidth: true
          Layout.preferredHeight: 32
          radius: height / 2
          color: modelData.primary ? pill.green : buttonMouse.containsMouse ? pill.theme.wellHover : pill.theme.well
          Behavior on color { MotionColorAnimation { theme: pill.theme } }
          scale: buttonMouse.pressed ? 0.97 : 1
          Behavior on scale { MotionAnimation { theme: pill.theme; pace: buttonMouse.pressed ? "press" : "standard" } }
          Text {
            anchors.centerIn: parent
            text: button.modelData.label
            color: button.modelData.primary ? "#ffffff" : pill.theme.text
            font.family: pill.theme.textFontFamily
            font.pixelSize: pill.theme.size.body
            font.weight: Font.DemiBold
          }
          MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.modelData.primary ? pill.zap.open() : pill.zap.dismiss()
          }
        }
      }
    }
  }

  // In a call: the phone and the time on the resting pill.
  Row {
    visible: !pill.ringing
    anchors.centerIn: parent
    spacing: 6
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: "󰏲"
      color: pill.green
      font.family: pill.theme.fontFamily
      font.pixelSize: 15
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: pill.zap.timeText(pill.zap.elapsed)
      color: pill.green
      font.family: pill.theme.textFontFamily
      font.pixelSize: pill.theme.size.body
      font.weight: Font.DemiBold
      font.features: { "tnum": 1 }
    }
  }
}
