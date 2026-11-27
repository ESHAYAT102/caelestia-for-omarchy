// name: Aurora
// description: Slow northern lights in your theme's colours, a hairline clock and glowing dots as you type
//
// caelestia original. Soft ribbons of light drift across a dark sky tinted by
// the wallpaper, the time sits in thin numerals, and the password is a hairline
// where each character lights a small orb. The line warms to the error colour
// on a wrong password and breathes while it is checked.
import QtQuick
import QtQuick.Effects
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: true
  flashOnFail: false
  showPasswordToggle: false

  readonly property real u: Math.min(width, height) / 100
  readonly property string face: {
    var want = ["Adwaita Sans", "Inter", "Noto Sans"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }
  readonly property color acc: Color.accent || "#a78bfa"
  readonly property color errc: (Color.lock && Color.lock.textError) || "#ff6b6b"
  // Three hues around the accent, for the ribbons.
  function hue(c, shift, sat, light) {
    var h = c.hslHue < 0 ? 0.7 : c.hslHue
    return Qt.hsla((h + shift + 1) % 1, sat, light, 1)
  }
  readonly property color c1: hue(acc, 0, 0.75, 0.55)
  readonly property color c2: hue(acc, 0.12, 0.8, 0.5)
  readonly property color c3: hue(acc, -0.14, 0.7, 0.45)
  readonly property bool moving: lock.videoPlaying && !lock.snapshotMode

  // ----- Sky -----
  Rectangle { anchors.fill: parent; color: "#05060a" }
  Image {
    id: wallpaper
    anchors.fill: parent
    source: lock.loadBackground ? lock.fileUrl(lock.backgroundPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    sourceSize.width: width / 4
    sourceSize.height: height / 4
    visible: false
  }
  MultiEffect {
    anchors.fill: parent
    source: wallpaper
    autoPaddingEnabled: false
    blurEnabled: true
    blur: 1
    blurMax: 64
    brightness: -0.55
    saturation: 0.2
    opacity: wallpaper.status === Image.Ready ? 0.9 : 0
  }

  // ----- Ribbons: blurred bands that drift and sway -----
  Item {
    id: sky
    anchors.fill: parent
    visible: false
    Repeater {
      model: [
        { c: lock.c1, y: 0.22, h: 0.16, w: 1.5, dur: 23000, amp: 0.10, rot: -12 },
        { c: lock.c2, y: 0.34, h: 0.12, w: 1.3, dur: 31000, amp: 0.14, rot: 8 },
        { c: lock.c3, y: 0.15, h: 0.10, w: 1.2, dur: 27000, amp: 0.08, rot: -4 },
        { c: lock.c1, y: 0.46, h: 0.08, w: 1.1, dur: 37000, amp: 0.12, rot: 14 }
      ]
      delegate: Rectangle {
        id: band
        required property var modelData
        required property int index
        width: lock.width * modelData.w
        height: lock.height * modelData.h
        radius: height / 2
        x: (lock.width - width) / 2 + lock.width * modelData.amp * Math.sin(phase * 2 * Math.PI)
        y: lock.height * modelData.y + lock.height * 0.03 * Math.cos(phase * 2 * Math.PI)
        rotation: modelData.rot + 6 * Math.sin(phase * 2 * Math.PI)
        property real phase: index / 4
        NumberAnimation on phase {
          from: band.index / 4; to: band.index / 4 + 1
          duration: band.modelData.dur
          loops: Animation.Infinite
          running: lock.moving
        }
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: "transparent" }
          GradientStop { position: 0.3; color: lock.withAlpha(band.modelData.c, 0.55) }
          GradientStop { position: 0.55; color: lock.withAlpha(band.modelData.c, 0.9) }
          GradientStop { position: 0.8; color: lock.withAlpha(band.modelData.c, 0.4) }
          GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: 0.55 + 0.25 * Math.sin(phase * 4 * Math.PI)
      }
    }
  }
  MultiEffect {
    anchors.fill: sky
    source: sky
    autoPaddingEnabled: false
    blurEnabled: true
    blur: 1
    blurMax: 64
    blurMultiplier: 2
    opacity: 0.85
  }
  // Ground the bottom so the field stays readable.
  Rectangle {
    anchors.fill: parent
    gradient: Gradient {
      GradientStop { position: 0.0; color: "transparent" }
      GradientStop { position: 0.55; color: "transparent" }
      GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.6) }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  // ----- Time -----
  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round(lock.height * 0.36 - height / 2)
    spacing: Math.round(lock.u * 1.2)
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Qt.formatDate(lock.now, "dddd  ·  d MMMM").toUpperCase()
      color: Qt.rgba(1, 1, 1, 0.7)
      font.family: lock.face
      font.pixelSize: Math.round(lock.u * 1.5)
      font.weight: Font.Medium
      font.letterSpacing: Math.round(lock.u * 0.5)
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: lock.clock("HH:mm")
      color: "#ffffff"
      renderType: Text.CurveRendering
      font.family: lock.face
      font.pixelSize: Math.round(lock.u * 19)
      font.weight: Font.Thin
      font.letterSpacing: -Math.round(lock.u * 0.4)
      font.features: { "tnum": 1 }
      layer.enabled: true
      layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: lock.withAlpha(lock.c1, 0.7)
        shadowBlur: 1
        shadowVerticalOffset: 0
        shadowHorizontalOffset: 0
      }
    }
  }

  // ----- Password: a hairline and a row of orbs -----
  Item {
    id: entry
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round(lock.height * 0.72)
    width: Math.round(lock.u * 34)
    height: Math.round(lock.u * 6)

    transform: Translate { id: nudge }
    SequentialAnimation {
      id: shake
      NumberAnimation { target: nudge; property: "x"; from: 0; to: -14; duration: 45 }
      NumberAnimation { target: nudge; property: "x"; from: -14; to: 11; duration: 65 }
      NumberAnimation { target: nudge; property: "x"; from: 11; to: -6; duration: 55 }
      NumberAnimation { target: nudge; property: "x"; from: -6; to: 0; duration: 45 }
    }
    Connections {
      target: lock
      function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shake.restart() }
    }

    LockInput {
      id: field
      lock: lock
      anchors.fill: parent
      opacity: 0
      cursorDelegate: Item {}
    }

    // Orbs, one per character, centred and spreading out.
    Row {
      anchors.centerIn: parent
      spacing: Math.round(lock.u * 1.1)
      Repeater {
        model: Math.min(lock.passwordText.length, 24)
        delegate: Rectangle {
          width: Math.round(lock.u * 0.9); height: width; radius: width / 2
          color: lock.errorState ? lock.errc : "#ffffff"
          scale: 0
          Component.onCompleted: scale = 1
          Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
          layer.enabled: true
          layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: lock.errorState ? lock.errc : lock.c2
            shadowBlur: 1
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
          }
        }
      }
    }
    Text {
      anchors.centerIn: parent
      visible: lock.passwordText.length === 0
      text: lock.authenticatingPassword ? "checking…"
        : lock.errorState ? lock.failureMessage.toLowerCase()
        : "type your password"
      color: lock.errorState ? lock.errc : Qt.rgba(1, 1, 1, 0.5)
      font.family: lock.face
      font.pixelSize: Math.round(lock.u * 1.4)
      font.letterSpacing: 1
    }

    // The hairline, which brightens from the middle as you type.
    Rectangle {
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      width: parent.width
      height: 1
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.5; color: lock.errorState ? lock.errc : Qt.rgba(1, 1, 1, 0.35) }
        GradientStop { position: 1; color: "transparent" }
      }
    }
    Rectangle {
      id: glow
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      height: 2
      radius: 1
      width: Math.min(parent.width, lock.passwordText.length * lock.u * 2.2)
      color: lock.errorState ? lock.errc : lock.c2
      Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
      SequentialAnimation on opacity {
        running: lock.authenticatingPassword
        loops: Animation.Infinite
        NumberAnimation { to: 0.25; duration: 450 }
        NumberAnimation { to: 1; duration: 450 }
      }
    }
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.round(lock.u * 3)
    text: lock.userName + "  @  " + lock.hostName
    color: Qt.rgba(1, 1, 1, 0.35)
    font.family: lock.face
    font.pixelSize: Math.round(lock.u * 1.2)
    font.letterSpacing: 2
  }
}
