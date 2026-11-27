// name: Pill
// description: The time drops out of a black pill into a huge rounded glass clock; the pill holds your password as dots
//
// caelestia original, built to match a lock screen shown in a saneAspect video.
// On lock the wallpaper dims, the time leaves the small black pill at the top
// and grows into a big rounded clock in the middle, made of the wallpaper
// itself, brightened (so what is behind the digits glows through them). The
// pill drops a little and shows a padlock; every character typed adds a dot
// and widens it. On unlock the clock flies back into the pill and the
// wallpaper brightens again (with caelestia's unlock hand-off, see
// patch-lock-designs in caelestia-mode).
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: false
  flashOnFail: false
  showPasswordToggle: false

  // The reference is 1920x1080; everything scales from its height.
  readonly property real k: height / 1080
  readonly property string rounded: {
    var want = ["SF Pro Rounded", "Nunito", "Varela Round", "Adwaita Sans"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }
  readonly property string sans: {
    var want = ["SF Pro Text", "Inter", "Adwaita Sans", "Noto Sans"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }
  readonly property color cream: "#e6e0d2"
  readonly property string timeText: {
    var h = lock.now.getHours()
    if (lock.twelveHour) h = h % 12 === 0 ? 12 : h % 12
    return h + ":" + Qt.formatDateTime(lock.now, "mm")
  }
  readonly property int typed: lock.passwordText.length

  // Timed off the reference at 60 fps:
  //   0-170 ms   the wallpaper dims
  //   ~180 ms    the time leaves the pill, which drops and shrinks (~110 ms)
  //   200-420 ms the clock grows from just under the pill to the middle
  // and the reverse on unlock.
  property real dim: 0      // 0 = desktop, 1 = dimmed
  property real settle: 0   // 0 = pill at rest with the time, 1 = locked pill
  property real fly: 0      // 0 = at the pill, 1 = big in the middle
  property bool flying: false
  Component.onCompleted: intro.start()
  SequentialAnimation {
    id: intro
    PauseAnimation { duration: 40 }
    NumberAnimation { target: lock; property: "dim"; to: 1; duration: 150; easing.type: Easing.OutQuad }
    ParallelAnimation {
      NumberAnimation { target: lock; property: "settle"; to: 1; duration: 140; easing.type: Easing.OutCubic }
      SequentialAnimation {
        PauseAnimation { duration: 20 }
        ScriptAction { script: lock.flying = true }
        NumberAnimation { target: lock; property: "fly"; to: 1; duration: 220; easing.type: Easing.OutCubic }
      }
    }
  }
  // The unlock hand-off: everything runs backwards, then the host lets go.
  onUnlockPlaybackChanged: if (unlockPlayback) { intro.stop(); lock.flying = true; outro.start() }
  SequentialAnimation {
    id: outro
    NumberAnimation { target: lock; property: "fly"; to: 0; duration: 200; easing.type: Easing.InCubic }
    ScriptAction { script: lock.flying = false }
    ParallelAnimation {
      NumberAnimation { target: lock; property: "settle"; to: 0; duration: 140; easing.type: Easing.OutCubic }
      NumberAnimation { target: lock; property: "dim"; to: 0; duration: 220; easing.type: Easing.OutQuad }
    }
    ScriptAction { script: lock.unlockFinished() }
  }

  // ----- Wallpaper, dimmed while locked -----
  Rectangle { anchors.fill: parent; color: "#000000" }
  Image {
    id: wallpaper
    anchors.fill: parent
    source: lock.loadBackground ? lock.fileUrl(lock.backgroundPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    sourceSize.width: width
    sourceSize.height: height
  }
  Rectangle {
    anchors.fill: parent
    color: "#000000"
    opacity: 0.23 * lock.dim
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  // ----- The glass clock -----
  // The wallpaper, softened and brightened: what the digits are made of.
  Item {
    id: glass
    anchors.fill: parent
    visible: false
    layer.enabled: true
    MultiEffect {
      anchors.fill: parent
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: true
      blur: 1.0
      blurMax: 64
      blurMultiplier: 0.45
      brightness: 0.41
      saturation: 0.25
    }
  }
  Item {
    id: digits
    anchors.fill: parent
    visible: false
    layer.enabled: true
    // Glyph by glyph, at the reference's measurements (cap height 204 px at
    // 1080p, centred on the screen). The "1" and the colon are drawn; the
    // other digits come from the rounded font, thickened a little.
    Row {
      id: big
      anchors.centerIn: parent
      Repeater {
        model: lock.timeText.split("")
        delegate: Item {
          id: slot
          required property string modelData
          required property int index
          readonly property string next: index + 1 < lock.timeText.length ? lock.timeText.charAt(index + 1) : ""
          readonly property real gap: next === "" ? 0
            : (modelData === ":" ? 18 : next === ":" ? 20 : (modelData === "1" || next === "1") ? 14 : 3) * lock.k
          width: glyph.width + gap
          height: 204 * lock.k
          Loader {
            id: glyph
            sourceComponent: slot.modelData === "1" ? one : slot.modelData === ":" ? colon : digit
            onLoaded: if (item.ch !== undefined) item.ch = slot.modelData
          }
        }
      }
    }
  }
  readonly property real thicken: 4.5 * k
  Component {
    id: one
    Item {
      width: 107 * lock.k; height: 204 * lock.k
      Rectangle { x: 49 * lock.k; width: 58 * lock.k; height: parent.height; radius: width / 2; color: "#ffffff" }
      Rectangle {
        width: 109 * lock.k; height: 52 * lock.k; radius: height / 2
        x: 50.5 * lock.k - width / 2; y: 39.5 * lock.k - height / 2
        rotation: -21.6
        color: "#ffffff"
      }
    }
  }
  Component {
    id: colon
    Item {
      width: 60 * lock.k; height: 204 * lock.k
      Rectangle { y: 51 * lock.k; width: parent.width; height: width; radius: width / 2; color: "#ffffff" }
      Rectangle { y: 145 * lock.k; width: parent.width; height: width; radius: width / 2; color: "#ffffff" }
    }
  }
  Component {
    id: digit
    Item {
      id: dg
      property string ch: "0"
      TextMetrics { id: tm; font: probe.font; text: dg.ch }
      readonly property rect ink: tm.tightBoundingRect
      // The reference digits run a little wider than the font's.
      readonly property real stretch: 1.06
      width: (ink.width + 2 * lock.thicken) * stretch
      height: 204 * lock.k
      transform: Scale { xScale: 1 }
      Text { id: probe; visible: false; font.family: lock.rounded; font.pixelSize: Math.round(271 * lock.k); font.weight: Font.Black }
      // The same glyph stamped around a small circle: a rounded, even bolding.
      Repeater {
        model: 9
        delegate: Text {
          required property int index
          readonly property real a: index * Math.PI / 4
          readonly property real r: index === 8 ? 0 : lock.thicken
          text: dg.ch
          color: "#ffffff"
          renderType: Text.CurveRendering
          font: probe.font
          x: (lock.thicken - dg.ink.x + r * Math.cos(a)) * dg.stretch
          transform: Scale { xScale: dg.stretch }
          // Baseline at the bottom of the 204 px cap height.
          y: dg.height - lock.thicken - tmAscent.ascent + r * Math.sin(a)
        }
      }
      FontMetrics { id: tmAscent; font: probe.font }
    }
  }
  Item {
    id: clock
    anchors.fill: parent
    visible: lock.flying
    // Flying: from just under the pill, at about a seventh of the size.
    readonly property real fromY: 88 * lock.k - lock.height / 2
    readonly property real fromScale: 0.15
    transform: [
      Scale {
        origin.x: clock.width / 2
        origin.y: clock.height / 2
        xScale: clock.fromScale + (1 - clock.fromScale) * lock.fly
        yScale: xScale
      },
      Translate { y: clock.fromY * (1 - lock.fly) }
    ]
    // A faint soft shadow under the digits.
    MultiEffect {
      anchors.fill: parent
      source: digits
      autoPaddingEnabled: false
      blurEnabled: true
      blur: 0.6
      blurMax: 20
      colorization: 1
      colorizationColor: "#000000"
      opacity: 0.28
      transform: Translate { y: 4 * lock.k }
    }
    MultiEffect {
      anchors.fill: parent
      source: glass
      maskEnabled: true
      maskSource: digits
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }

  // ----- The pill -----
  // At rest: 84x30 at the top with the time. Locked: 51x32 a little lower
  // with a padlock, widening by 12 px a dot.
  readonly property real pillY0: 15 * k
  readonly property real pillY1: 42 * k
  readonly property real lockedW: Math.max(51, lock.authenticatingPassword ? 51 : 24 + 12 * Math.min(lock.typed, 40)) * k
  readonly property real restW: Math.max(84 * k, restLabel.implicitWidth + 40 * k)

  LockInput {
    id: field
    lock: lock
    x: -1000; width: 10; height: 10
    opacity: 0
    cursorDelegate: Item {}
  }

  Item {
    id: pillBox
    property real lockedWidth: lock.lockedW
    Behavior on lockedWidth { SpringAnimation { spring: 5; damping: 0.38; mass: 0.6; epsilon: 0.25 } }
    width: lock.restW + (pillBox.lockedWidth - lock.restW) * lock.settle
    height: (30 + 2 * lock.settle) * lock.k
    x: (lock.width - width) / 2 + nudge.x
    y: lock.pillY0 + (lock.pillY1 - lock.pillY0) * lock.settle

    property real nudgeX: 0
    QtObject { id: nudge; property real x: 0 }
    SequentialAnimation {
      id: shake
      NumberAnimation { target: nudge; property: "x"; from: 0; to: -12; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: -12; to: 10; duration: 70 }
      NumberAnimation { target: nudge; property: "x"; from: 10; to: -6; duration: 60 }
      NumberAnimation { target: nudge; property: "x"; from: -6; to: 3; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: 3; to: 0; duration: 40 }
    }
    Connections {
      target: lock
      function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shake.restart() }
    }

    RectangularShadow {
      anchors.fill: parent
      radius: height / 2
      offset.y: 4 * lock.k
      blur: 18 * lock.k
      spread: 0
      color: Qt.rgba(0, 0, 0, 0.45)
    }
    Rectangle {
      id: pill
      anchors.fill: parent
      radius: height / 2
      color: "#000000"
      clip: true

      // At rest: the time.
      Text {
        id: restLabel
        anchors.centerIn: parent
        text: lock.timeText
        color: lock.cream
        opacity: lock.flying ? 0 : 1 - lock.settle
        visible: opacity > 0
        font.family: lock.sans
        font.pixelSize: Math.round(15 * lock.k)
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
      }

      // Locked, nothing typed: a padlock.
      Shape {
        id: padlock
        anchors.centerIn: parent
        width: 11 * lock.k; height: 13 * lock.k
        opacity: lock.typed === 0 && !lock.authenticatingPassword ? Math.max(0, lock.settle * 2 - 1) : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        preferredRendererType: Shape.CurveRenderer
        readonly property real sw: 1.3 * lock.k
        ShapePath {
          strokeColor: lock.cream
          strokeWidth: padlock.sw
          fillColor: "transparent"
          capStyle: ShapePath.RoundCap
          // Shackle.
          startX: 2.6 * lock.k; startY: 6 * lock.k
          PathLine { x: 2.6 * lock.k; y: 3.9 * lock.k }
          PathArc { x: 8.4 * lock.k; y: 3.9 * lock.k; radiusX: 2.9 * lock.k; radiusY: 2.9 * lock.k }
          PathLine { x: 8.4 * lock.k; y: 6 * lock.k }
        }
        ShapePath {
          strokeColor: lock.cream
          strokeWidth: padlock.sw
          fillColor: "transparent"
          joinStyle: ShapePath.RoundJoin
          // Body.
          PathRectangle { x: 0.65 * lock.k; y: 6 * lock.k; width: 9.7 * lock.k; height: 6.4 * lock.k; radius: 1.6 * lock.k }
        }
        Rectangle {
          x: 4.6 * lock.k; y: 8.3 * lock.k
          width: 1.8 * lock.k; height: width; radius: width / 2
          color: lock.cream
        }
      }

      // Typing: a dot per character, the newest fading in.
      Row {
        id: dots
        anchors.centerIn: parent
        spacing: 6 * lock.k
        opacity: lock.authenticatingPassword ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 220 } }
        Repeater {
          model: Math.min(lock.typed, 40)
          delegate: Rectangle {
            width: 6 * lock.k; height: width; radius: width / 2
            color: lock.cream
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: 180 } }
          }
        }
      }
    }
  }
}
