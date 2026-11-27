// name: Constellation
// description: A quiet night sky; every character you type lights a star and draws the constellation
//
// caelestia original. A field of stars twinkles over a dark sky tinted by the
// wallpaper. The clock sits in a monospaced face in the middle; each character
// of the password lights the next star of a constellation around it, joined by
// thin lines. A wrong password turns them red and lets them fade.
import QtQuick
import QtQuick.Effects
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: false
  flashOnFail: false
  showPasswordToggle: false

  readonly property real u: Math.min(width, height) / 100
  readonly property string mono: {
    var want = ["iA Writer Mono S", "JetBrainsMono Nerd Font", "Adwaita Mono"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }
  readonly property color acc: Color.accent || "#a78bfa"
  readonly property color errc: "#ff6b6b"
  readonly property color lit: lock.errorState ? errc : Qt.lighter(acc, 1.5)
  readonly property int typed: Math.min(lock.passwordText.length, stars.length)
  readonly property bool moving: lock.videoPlaying && !lock.snapshotMode

  // A seeded generator so the sky is the same every time.
  function rng(seed) {
    var s = seed
    return function() { s = (s * 16807) % 2147483647; return (s - 1) / 2147483646 }
  }
  readonly property var field_: {
    var r = rng(1337), out = []
    for (var i = 0; i < 170; i++)
      out.push({ x: r(), y: r(), s: 0.5 + r() * r() * 2.4, a: 0.25 + r() * 0.6, d: 2200 + r() * 5000, p: r() })
    return out
  }
  // The constellation: points on a loose, irregular ring around the clock.
  readonly property var stars: {
    var r = rng(4242), out = []
    var n = 20
    for (var i = 0; i < n; i++) {
      var t = -Math.PI / 2 + i / n * Math.PI * 2 + (r() - 0.5) * 0.25
      var rx = 0.30 + (r() - 0.5) * 0.08, ry = 0.30 + (r() - 0.5) * 0.1
      out.push({ x: 0.5 + rx * Math.cos(t) * (lock.height / lock.width), y: 0.46 + ry * Math.sin(t), s: 1.6 + r() * 1.4 })
    }
    return out
  }

  // ----- Sky -----
  Rectangle {
    anchors.fill: parent
    gradient: Gradient {
      GradientStop { position: 0; color: "#04050b" }
      GradientStop { position: 1; color: "#0b0a18" }
    }
  }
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
    brightness: -0.7
    saturation: 0.3
    opacity: wallpaper.status === Image.Ready ? 0.7 : 0
  }
  // A faint band of milky way.
  Rectangle {
    width: lock.width * 1.6
    height: lock.height * 0.35
    anchors.centerIn: parent
    rotation: -24
    radius: height / 2
    opacity: 0.12
    gradient: Gradient {
      orientation: Gradient.Vertical
      GradientStop { position: 0; color: "transparent" }
      GradientStop { position: 0.5; color: Qt.lighter(lock.acc, 1.3) }
      GradientStop { position: 1; color: "transparent" }
    }
    layer.enabled: true
    layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: false }
  }

  // Twinkling stars.
  Repeater {
    model: lock.field_
    delegate: Rectangle {
      required property var modelData
      x: modelData.x * lock.width
      y: modelData.y * lock.height
      width: modelData.s; height: width; radius: width / 2
      color: "#ffffff"
      opacity: modelData.a
      SequentialAnimation on opacity {
        running: lock.moving
        loops: Animation.Infinite
        PauseAnimation { duration: modelData.p * 3000 }
        NumberAnimation { to: modelData.a * 0.25; duration: modelData.d; easing.type: Easing.InOutSine }
        NumberAnimation { to: modelData.a; duration: modelData.d; easing.type: Easing.InOutSine }
      }
    }
  }
  // Now and then, a shooting star.
  Rectangle {
    id: meteor
    property real sx: 0
    property real sy: 0
    property real t: 0
    x: sx + t * lock.u * 22
    y: sy + t * lock.u * 12
    width: lock.u * 14; height: 1.5
    rotation: 28
    transformOrigin: Item.Right
    opacity: 0
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: "transparent" }
      GradientStop { position: 1; color: "#ffffff" }
    }
    SequentialAnimation {
      running: lock.moving
      loops: Animation.Infinite
      PauseAnimation { duration: 9000 }
      ScriptAction { script: { meteor.sx = lock.width * (0.15 + Math.random() * 0.6); meteor.sy = lock.height * (0.05 + Math.random() * 0.2) } }
      ParallelAnimation {
        NumberAnimation { target: meteor; property: "opacity"; from: 0; to: 0.9; duration: 180 }
        NumberAnimation { target: meteor; property: "t"; from: 0; to: 1; duration: 700; easing.type: Easing.InQuad }
        SequentialAnimation {
          PauseAnimation { duration: 400 }
          NumberAnimation { target: meteor; property: "opacity"; to: 0; duration: 300 }
        }
      }
      PauseAnimation { duration: 14000 }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  // ----- The constellation -----
  Canvas {
    id: lines
    anchors.fill: parent
    property int count: lock.typed
    property color ink: lock.lit
    onCountChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      if (count < 2) return
      ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.45)
      ctx.lineWidth = 1
      ctx.beginPath()
      for (var i = 0; i < count; i++) {
        var p = lock.stars[i]
        if (i === 0) ctx.moveTo(p.x * width, p.y * height)
        else ctx.lineTo(p.x * width, p.y * height)
      }
      if (count === lock.stars.length) ctx.closePath()
      ctx.stroke()
    }
  }
  Repeater {
    model: lock.stars
    delegate: Item {
      id: star
      required property var modelData
      required property int index
      readonly property bool on: index < lock.typed
      x: modelData.x * lock.width - width / 2
      y: modelData.y * lock.height - height / 2
      width: 40; height: 40
      // Dim placeholder.
      Rectangle {
        anchors.centerIn: parent
        width: 2; height: 2; radius: 1
        color: "#ffffff"
        opacity: star.on ? 0 : 0.18
      }
      Rectangle {
        id: core
        anchors.centerIn: parent
        width: star.modelData.s * 2.6; height: width; radius: width / 2
        color: "#ffffff"
        scale: star.on ? 1 : 0
        opacity: star.on ? 1 : 0
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 3 } }
        Behavior on opacity { NumberAnimation { duration: lock.errorState ? 900 : 160 } }
        layer.enabled: true
        layer.effect: MultiEffect {
          shadowEnabled: true
          shadowColor: lock.lit
          shadowBlur: 1
          shadowScale: 2.2
          shadowHorizontalOffset: 0
          shadowVerticalOffset: 0
        }
      }
    }
  }

  // ----- Clock -----
  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round(lock.height * 0.46 - height / 2)
    spacing: Math.round(lock.u * 1.4)
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: lock.clock("HH:mm")
      color: "#ffffff"
      font.family: lock.mono
      font.pixelSize: Math.round(lock.u * 10)
      font.weight: Font.Light
      font.letterSpacing: Math.round(lock.u * 0.6)
      renderType: Text.CurveRendering
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Qt.formatDate(lock.now, "ddd d MMM yyyy").toLowerCase()
      color: Qt.rgba(1, 1, 1, 0.55)
      font.family: lock.mono
      font.pixelSize: Math.round(lock.u * 1.5)
      font.letterSpacing: Math.round(lock.u * 0.3)
    }
  }

  LockInput {
    id: field
    lock: lock
    x: -1000; width: 10; height: 10
    opacity: 0
    cursorDelegate: Item {}
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.round(lock.u * 5)
    text: lock.authenticatingPassword ? "reading the stars…"
      : lock.errorState ? lock.failureMessage.toLowerCase()
      : lock.typed > 0 ? "press enter"
      : "type to draw your constellation"
    color: lock.errorState ? lock.errc : Qt.rgba(1, 1, 1, 0.45)
    font.family: lock.mono
    font.pixelSize: Math.round(lock.u * 1.35)
    font.letterSpacing: 1
    SequentialAnimation on opacity {
      running: lock.authenticatingPassword
      loops: Animation.Infinite
      NumberAnimation { to: 0.3; duration: 500 }
      NumberAnimation { to: 1; duration: 500 }
    }
  }
}
