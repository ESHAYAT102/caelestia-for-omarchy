import QtQuick
import QtQuick.Layouts
import "../../components"
import "../meetings"

// ZapFast's call on the island (see ZapFastAddon): ringing, WhatsApp's green
// phone pulsing beside who's calling and Dismiss / Open; in a call, the
// length at the edges of the resting pill, the clock between.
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

  // Ringing: the caller's picture and name, then pick and hang.
  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: 16
    anchors.rightMargin: 16
    spacing: 12
    visible: pill.ringing

    // The picture (when ZapFast sent one), else the name's initial.
    Item {
      Layout.preferredWidth: 46
      Layout.preferredHeight: 46
      // Rings spreading from it, as a phone ringing.
      Repeater {
        model: 2
        delegate: Rectangle {
          required property int index
          anchors.centerIn: parent
          width: 46; height: 46; radius: 23
          color: "transparent"
          border.width: 2
          border.color: pill.green
          opacity: 0
          SequentialAnimation on opacity {
            running: pill.ringing && pill.visible
            loops: Animation.Infinite
            PauseAnimation { duration: index * 700 }
            NumberAnimation { from: 0.5; to: 0; duration: 1400; easing.type: Easing.OutCubic }
            PauseAnimation { duration: (1 - index) * 700 }
          }
          SequentialAnimation on scale {
            running: pill.ringing && pill.visible
            loops: Animation.Infinite
            PauseAnimation { duration: index * 700 }
            NumberAnimation { from: 1; to: 1.5; duration: 1400; easing.type: Easing.OutCubic }
            PauseAnimation { duration: (1 - index) * 700 }
          }
        }
      }
      Rectangle {
        id: pfp
        anchors.fill: parent
        radius: width / 2
        color: pill.theme.well
        clip: true
        Text {
          anchors.centerIn: parent
          visible: photo.status !== Image.Ready
          text: pill.zap.caller ? pill.zap.caller.charAt(0).toUpperCase() : "󰏲"
          color: pill.theme.text
          font.family: pill.zap.caller ? pill.theme.textFontFamily : pill.theme.fontFamily
          font.pixelSize: pill.zap.caller ? 22 : 20
          font.weight: Font.DemiBold
        }
        Image {
          id: photo
          anchors.fill: parent
          source: pill.zap.callerImage
          sourceSize.width: 128
          sourceSize.height: 128
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          visible: status === Image.Ready
          layer.enabled: true
          layer.smooth: true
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
        font.pixelSize: pill.theme.size.body + 2
        font.weight: Font.DemiBold
      }
      Text {
        width: parent.width
        text: (pill.zap.video ? "Video call" : "Voice call") + " · " + pill.zap.timeText(pill.zap.elapsed)
        elide: Text.ElideRight
        color: pill.theme.secondary
        font.family: pill.theme.textFontFamily
        font.pixelSize: pill.theme.size.callout
        font.features: { "tnum": 1 }
      }
    }

    // pick (opens ZapFast to answer) and hang (dismisses).
    Repeater {
      model: [{ color: "#25d366", pick: true }, { color: "#ff453a", pick: false }]
      delegate: Rectangle {
        id: button
        required property var modelData
        Layout.preferredWidth: 46
        Layout.preferredHeight: 46
        radius: width / 2
        color: modelData.color
        scale: buttonMouse.pressed ? 0.92 : buttonMouse.containsMouse ? 1.06 : 1
        Behavior on scale { MotionAnimation { theme: pill.theme; pace: buttonMouse.pressed ? "press" : "standard" } }
        CallIcon {
          anchors.centerIn: parent
          name: button.modelData.pick ? "phone" : "phone.down"
          size: 22
          color: "#ffffff"
        }
        MouseArea {
          id: buttonMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: button.modelData.pick ? pill.zap.open() : pill.zap.dismiss()
        }
      }
    }
  }

  // In a call: the phone leading and the time trailing, the island's clock kept between them.
  Text {
    visible: !pill.ringing
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    text: "󰏲"
    color: pill.green
    font.family: pill.theme.fontFamily
    font.pixelSize: 15
  }
  Text {
    visible: !pill.ringing
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    text: pill.zap.timeText(pill.zap.elapsed)
    color: pill.green
    font.family: pill.theme.textFontFamily
    font.pixelSize: pill.theme.size.body
    font.weight: Font.DemiBold
    font.features: { "tnum": 1 }
  }
}
