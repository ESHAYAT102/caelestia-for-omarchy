import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../../components"

// The audio view (see AudioAddon): a volume slider from 0 to 150%, mute, and
// the outputs. ←/→ (or the wheel) change the volume 5% at a time, M mutes,
// Esc closes.
Item {
  id: view
  required property var host
  property bool active: false
  readonly property var theme: host.theme
  readonly property real maxVolume: 1.5

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property bool hasSink: !!(sink && sink.audio)
  readonly property bool muted: hasSink && sink.audio.muted
  readonly property real volume: hasSink ? sink.audio.volume : 0
  readonly property var outputs: {
    var nodes = Pipewire.nodes ? Pipewire.nodes.values : []
    return nodes.filter(function(n) { return n && n.isSink && !n.isStream && n.audio })
  }
  PwObjectTracker { objects: view.outputs.concat(view.sink ? [view.sink] : []) }

  function setVolume(v) {
    if (!hasSink) return
    sink.audio.volume = Math.max(0, Math.min(maxVolume, v))
    if (sink.audio.muted && v > 0) sink.audio.muted = false
  }
  function nudge(step) { setVolume(Math.round((volume + step) * 100) / 100) }
  function name(node) { return String(node.description || node.nickname || node.name || "") }

  implicitHeight: layout.implicitHeight
  onActiveChanged: if (active) Qt.callLater(function() { view.forceActiveFocus() })
  Keys.onEscapePressed: host.view = "rest"
  Keys.onLeftPressed: nudge(-0.05)
  Keys.onDownPressed: nudge(-0.05)
  Keys.onRightPressed: nudge(0.05)
  Keys.onUpPressed: nudge(0.05)
  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_M) { if (hasSink) sink.audio.muted = !sink.audio.muted; event.accepted = true }
  }

  readonly property color over: "#ff9f0a"   // past 100%
  readonly property color fillColor: volume > 1.0001 ? over : "#ececec"

  ColumnLayout {
    id: layout
    width: parent.width
    spacing: 14

    // Title, the level, and mute.
    RowLayout {
      Layout.fillWidth: true
      spacing: 12
      Rectangle {
        Layout.preferredWidth: 40
        Layout.preferredHeight: 40
        radius: 20
        color: view.muted ? view.theme.well : Qt.rgba(view.theme.accent.r, view.theme.accent.g, view.theme.accent.b, 0.22)
        Behavior on color { MotionColorAnimation { theme: view.theme } }
        Text {
          anchors.centerIn: parent
          text: view.muted || view.volume <= 0 ? "󰖁" : view.volume < 0.34 ? "󰕿" : view.volume < 0.67 ? "󰖀" : "󰕾"
          color: view.muted ? view.theme.secondary : view.theme.accent
          font.family: view.theme.fontFamily
          font.pixelSize: 20
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (view.hasSink) view.sink.audio.muted = !view.sink.audio.muted
        }
      }
      Column {
        Layout.fillWidth: true
        spacing: 1
        Text {
          width: parent.width
          text: view.hasSink ? view.name(view.sink) : "No audio output"
          elide: Text.ElideRight
          color: view.theme.text
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.body + 1
          font.weight: Font.DemiBold
        }
        Text {
          width: parent.width
          text: view.muted ? "Muted" : "Output"
          color: view.theme.secondary
          font.family: view.theme.textFontFamily
          font.pixelSize: view.theme.size.callout
        }
      }
      Text {
        text: Math.round(view.volume * 100) + "%"
        color: view.muted ? view.theme.secondary : view.volume > 1.0001 ? view.over : view.theme.text
        font.family: view.theme.textFontFamily
        font.pixelSize: view.theme.size.body + 4
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
      }
    }

    // The slider, 0 to 150%, with a mark at 100%.
    Item {
      id: slider
      Layout.fillWidth: true
      Layout.preferredHeight: 24
      readonly property real level: view.muted ? 0 : Math.max(0, Math.min(1, view.volume / view.maxVolume))
      property real shown: level
      Behavior on shown { enabled: !drag.pressed; MotionAnimation { theme: view.theme; pace: "quick" } }

      Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 10
        radius: height / 2
        color: view.theme.fill(drag.containsMouse ? "stronger" : "strong")
        border.width: 1
        border.color: view.theme.fill("quiet")
        Behavior on color { MotionColorAnimation { theme: view.theme } }
      }
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        height: track.height
        radius: height / 2
        width: Math.max(height, parent.width * slider.shown)
        color: view.fillColor
        Behavior on color { MotionColorAnimation { theme: view.theme } }
      }
      // 100%.
      Rectangle {
        x: slider.width / view.maxVolume - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: track.height + 6
        radius: 1
        color: view.volume > 1.0001 ? Qt.rgba(0, 0, 0, 0.35) : Qt.rgba(1, 1, 1, 0.35)
      }
      Text {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: "0%"
        color: slider.shown > 0.08 ? "#222222" : view.theme.secondary
        font.family: view.theme.textFontFamily
        font.pixelSize: view.theme.size.callout
        visible: false
      }
      MouseArea {
        id: drag
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function at(mx) {
          var v = Math.max(0, Math.min(1, mx / width)) * view.maxVolume
          // A light pull to exactly 100% and 0%.
          if (Math.abs(v - 1) < 0.03) v = 1
          if (v < 0.02) v = 0
          view.setVolume(v)
        }
        onPressed: function(m) { at(m.x) }
        onPositionChanged: function(m) { if (pressed) at(m.x) }
        onWheel: function(w) { view.nudge(w.angleDelta.y > 0 ? 0.05 : -0.05) }
      }
    }

    // The outputs.
    Column {
      Layout.fillWidth: true
      spacing: 6
      visible: view.outputs.length > 1
      Repeater {
        model: view.outputs
        delegate: Rectangle {
          id: row
          required property var modelData
          readonly property bool current: modelData === view.sink
          width: parent.width
          height: 34
          radius: 17
          color: current ? Qt.rgba(view.theme.accent.r, view.theme.accent.g, view.theme.accent.b, 0.2)
            : rowMouse.containsMouse ? view.theme.wellHover : view.theme.well
          Behavior on color { MotionColorAnimation { theme: view.theme } }
          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10
            Text {
              text: "󰓃"
              color: row.current ? view.theme.accent : view.theme.secondary
              font.family: view.theme.fontFamily
              font.pixelSize: 15
            }
            Text {
              Layout.fillWidth: true
              text: view.name(row.modelData)
              elide: Text.ElideRight
              color: view.theme.text
              font.family: view.theme.textFontFamily
              font.pixelSize: view.theme.size.callout
            }
            Text {
              visible: row.current
              text: "󰄬"
              color: view.theme.accent
              font.family: view.theme.fontFamily
              font.pixelSize: 14
            }
          }
          MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Pipewire.preferredDefaultAudioSink = row.modelData
          }
        }
      }
    }
  }
}
