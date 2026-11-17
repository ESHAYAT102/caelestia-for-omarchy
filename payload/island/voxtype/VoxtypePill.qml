import QtQuick
import "../../components"

// Voxtype on the island (see VoxtypeAddon): recording, a pulsing red dot, level
// bars and the length; transcribing, a spinner and "Transcribing". The ×
// cancels what's being recorded.
Item {
  id: pill
  required property var vox
  readonly property var host: vox.host
  readonly property var theme: host.theme
  readonly property bool recording: vox.phase === "recording"
  readonly property color red: "#ff453a"

  opacity: vox.pillShown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { MotionAnimation { theme: pill.theme; pace: "fade"; curve: "fade" } }

  // Leading: the recording dot, or the spinner while transcribing.
  Item {
    id: lead
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    width: 20; height: 20

    Rectangle {
      id: dot
      anchors.centerIn: parent
      width: 12; height: 12; radius: 6
      color: pill.red
      visible: pill.recording
      SequentialAnimation on opacity {
        running: pill.recording && pill.visible
        loops: Animation.Infinite
        NumberAnimation { from: 1; to: 0.35; duration: 700; easing.type: Easing.InOutSine }
        NumberAnimation { from: 0.35; to: 1; duration: 700; easing.type: Easing.InOutSine }
      }
    }
    Rectangle {
      id: ring
      anchors.centerIn: parent
      width: 12; height: 12; radius: 6
      color: "transparent"
      border.width: 2
      border.color: pill.red
      visible: pill.recording
      SequentialAnimation {
        running: pill.recording && pill.visible
        loops: Animation.Infinite
        ParallelAnimation {
          NumberAnimation { target: ring; property: "scale"; from: 1; to: 1.7; duration: 1400; easing.type: Easing.OutCubic }
          NumberAnimation { target: ring; property: "opacity"; from: 0.6; to: 0; duration: 1400; easing.type: Easing.OutCubic }
        }
      }
    }
    // Spinner: an arc turning.
    Canvas {
      id: spinner
      anchors.fill: parent
      visible: !pill.recording
      onPaint: {
        var c = getContext("2d")
        c.reset()
        c.lineWidth = 2.5
        c.lineCap = "round"
        c.strokeStyle = Qt.rgba(1, 1, 1, 0.9)
        c.beginPath()
        c.arc(width / 2, height / 2, 7.5, 0, Math.PI * 1.4)
        c.stroke()
      }
      RotationAnimator on rotation {
        running: !pill.recording && pill.visible
        loops: Animation.Infinite
        from: 0; to: 360; duration: 900
      }
    }
  }

  // Middle: level bars while recording, the word while transcribing.
  Row {
    id: bars
    anchors.left: lead.right
    anchors.leftMargin: 10
    anchors.verticalCenter: parent.verticalCenter
    spacing: 3
    visible: pill.recording
    Repeater {
      model: 5
      delegate: Rectangle {
        required property int index
        anchors.verticalCenter: parent.verticalCenter
        width: 3; radius: 1.5
        color: Qt.rgba(1, 1, 1, 0.85)
        height: 6
        SequentialAnimation on height {
          running: pill.recording && pill.visible
          loops: Animation.Infinite
          PauseAnimation { duration: (index * 83) % 400 }
          NumberAnimation { to: 6 + ((index * 7) % 5) * 3.2; duration: 240 + (index % 3) * 70; easing.type: Easing.InOutSine }
          NumberAnimation { to: 4; duration: 260 + (index % 4) * 50; easing.type: Easing.InOutSine }
        }
      }
    }
  }
  Text {
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    visible: !pill.recording
    text: "Transcribing"
    color: pill.theme.text
    font.family: pill.theme.textFontFamily
    font.pixelSize: pill.theme.size.body
    font.weight: Font.Medium
  }

  // Trailing: the length, with a cancel.
  Row {
    anchors.right: parent.right
    anchors.rightMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    spacing: 8
    visible: pill.recording
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: pill.vox.timeText(pill.vox.elapsed)
      color: pill.theme.text
      font.family: pill.theme.textFontFamily
      font.pixelSize: pill.theme.size.body
      font.weight: Font.Medium
      font.features: { "tnum": 1 }
    }
    Rectangle {
      width: 18; height: 18; radius: 9
      anchors.verticalCenter: parent.verticalCenter
      color: cancelMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.16)
      Text {
        anchors.centerIn: parent
        text: "×"
        color: pill.theme.text
        font.pixelSize: 14
        font.weight: Font.Bold
      }
      MouseArea {
        id: cancelMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.vox.control("cancel")
      }
    }
  }
}
