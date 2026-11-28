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
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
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
    if (!lock.h24) h = h % 12 === 0 ? 12 : h % 12
    return h + ":" + Qt.formatDateTime(lock.now, "mm:ss")
  }
  // Always eight slots, h h : m m : s s. With a one-digit hour the first
  // slot is empty and folds to nothing, so going from 9 to 10 grows the
  // clock smoothly (and rolls the new digit in) instead of rebuilding it.
  readonly property var clockChars: {
    var t = lock.timeText
    if (t.length === 7) t = " " + t
    return t.split("").map(function(c) { return c === " " ? "" : c })
  }
  readonly property int typed: lock.passwordText.length

  // ----- Typing -----
  // The row of dots, the pill's width and its growth all follow two springs, so
  // they move as one body, and a key struck mid-move only bends the motion
  // instead of restarting it:
  //   dotCount  how many dots there are, in between whole numbers while one
  //             buds off the end of the row (or sinks back into it)
  //   merge     0 = a row, 1 = all drawn together into one, on submit
  property int heldDots: 0          // the row as it was when submitted
  property bool submitted: false
  readonly property bool checking: lock.authenticatingPassword || lock.leaving
  onTypedChanged: if (typed > 0) { heldDots = Math.min(typed, 40); submitted = false }
  onCheckingChanged: if (checking) submitted = true
  property real dotCount: checking ? heldDots : Math.min(typed, 40)
  Behavior on dotCount { SpringAnimation { spring: 5; damping: 0.45; epsilon: 0.001 } }
  property real merge: checking || submitted && typed === 0 ? 1 : 0
  Behavior on merge { SpringAnimation { spring: 5; damping: 0.45; epsilon: 0.001 } }
  // While the password is checked, the one dot breathes.
  property real pulse: 0
  SequentialAnimation {
    running: lock.authenticatingPassword
    loops: Animation.Infinite
    onRunningChanged: if (!running) pulseOff.restart()
    NumberAnimation { target: lock; property: "pulse"; to: 1; duration: 360; easing.type: Easing.InOutSine }
    NumberAnimation { target: lock; property: "pulse"; to: 0; duration: 360; easing.type: Easing.InOutSine }
  }
  NumberAnimation { id: pulseOff; target: lock; property: "pulse"; to: 0; duration: 200; easing.type: Easing.OutCubic }

  // The Island's own settings, so the lock starts from the notch exactly as
  // it sits on the desktop (its clock, its font, notch or floating).
  property var island: ({})
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/island.json"
    printErrors: false
    // Read before the first frame: until it was, the island counted as the
    // default notch style, and a black square-topped notch flashed at the top
    // before the real (floating) island's shape took over.
    blockLoading: true
    onLoaded: { try { lock.island = JSON.parse(typeof text === "function" ? text() : __text) } catch (e) { lock.island = ({}) } lock.settingsRead = true }
    onLoadFailed: lock.settingsRead = true
  }
  readonly property bool notch: lock.island.notch !== false
  readonly property bool h24: lock.island.clock24h === true
  readonly property string islandFont: {
    var mode = lock.island.textFontMode || "island"
    var custom = String(lock.island.customFont || "").trim()
    if (mode === "custom" && custom) return custom
    if (mode === "omarchy") return Style.font.menuFamily || Style.font.family
    return "Adwaita Sans"
  }
  readonly property real islandTextPx: Math.max(1, Math.round(15 * (lock.island.textScale > 0 ? lock.island.textScale : 1)))
  readonly property string notchText: {
    var en = Qt.locale("en_US")
    var t = lock.h24 ? en.toString(lock.now, "HH:mm:ss")
      : lock.island.clockAmPm === false ? en.toString(lock.now, "h:mm:ss")
      : en.toString(lock.now, "h:mm:ss AP")
    switch (lock.island.clockFormat) {
    case "day": return en.toString(lock.now, "ddd") + " " + t
    case "date": return en.toString(lock.now, "d MMM") + " " + t
    case "short": return en.toString(lock.now, "ddd d MMM") + " " + t
    case "weekday": return en.toString(lock.now, "dddd") + " " + t
    case "full": return en.toString(lock.now, "dddd d MMMM") + " " + t
    default: return t
    }
  }
  // The Island draws at 0.7 of its own units.
  readonly property real ui: 0.7
  readonly property real notchH: (lock.notch ? 36 : 40) * ui
  readonly property real notchY: lock.notch ? 0 : 8 * ui
  readonly property real notchW: (100 + Math.max(0, Math.ceil(notchMetrics.advanceWidth) + 56 - 100) + (lock.notch ? 45 : 16)) * ui
  readonly property real notchRadius: lock.notch ? Math.min(notchH / 2, 16 * ui) : notchH / 2

  // The island as it was when locking (busy with media, a download, an
  // agent...), which the service records beside the desktop grab. The pill
  // starts from that shape, with what it showed, instead of the bare clock.
  property var islandShot: null
  FileView {
    path: lock.desktopPath ? lock.desktopPath.replace(/[^\/]+$/, "island.json") : ""
    printErrors: false
    blockLoading: true
    onLoaded: {
      try {
        var g = JSON.parse(typeof text === "function" ? text() : __text)
        var scr = lock.desktopPath.replace(/^.*\//, "").replace(/\.ppm$/, "").replace(/-\d+$/, "")
        lock.islandShot = g && g.screen === scr && g.w > 4 && g.h > 4 && g.y + g.h > 2 ? g : null
      } catch (e) { lock.islandShot = null }
      lock.shotRead = true
    }
    onLoadFailed: lock.shotRead = true
  }
  // The pill only shows once it knows what it starts from: the island's style
  // and, with a desktop grab, the island's shape in it. Before that it drew
  // the default notch for a frame or two, a black box over the real island.
  property bool settingsRead: false
  property bool shotRead: false
  property bool geometryTimedOut: false
  Timer { interval: 400; running: true; onTriggered: lock.geometryTimedOut = true }
  readonly property bool geometryReady: geometryTimedOut
    || settingsRead && (shotRead || !desktopPath) && (desktopShot.status !== Image.Loading)
  readonly property bool fromShot: islandShot !== null && hasDesktop
  // Locking starts from the grabbed island; unlocking ends on the live one.
  readonly property var endIsland: leaving && islandLive ? islandLive : fromShot ? islandShot : null
  readonly property real startW: endIsland ? endIsland.w : notchW
  readonly property real startH: endIsland ? endIsland.h : notchH
  readonly property real startY: endIsland ? endIsland.y : notchY
  readonly property real startTop: endIsland ? endIsland.top : (notch ? 0 : notchRadius)
  readonly property real startBottom: endIsland ? endIsland.bottom : notchRadius
  // Ending on the bare clock: draw it, as the island will.
  readonly property bool endsAtRest: !endIsland || Math.abs(endIsland.w - notchW) < 2 && Math.abs(endIsland.h - notchH) < 2

  // Locking: the desktop blurs away, the notch drops into the pill and the
  // clock grows from just under it to the middle, all at once, under half a
  // second from first frame to rest (see intro below).
  // Unlock (also off the reference): the dots grey and drift off as the pill
  // shrinks, the clock flies up into it, and it rises back into the notch.
  property real dim: 0      // 0 = desktop, 1 = dimmed
  property real settle: 0   // 0 = the notch, 1 = the locked pill
  property real fly: 0      // 0 = at the pill, 1 = big in the middle
  property bool flying: false
  property bool leaving: false
  // The desktop as it was the moment before locking (the service grabs it),
  // which blurs and fades into the wallpaper before the pill drops.
  property string desktopPath: ""
  property real reveal: 0   // 0 = the desktop, 1 = the lock screen
  readonly property bool hasDesktop: desktopShot.status === Image.Ready
  // Start with the first frame the design is really on screen: it is built
  // before the compositor shows it, and starting at creation skipped the first
  // part of the animation. The fallback covers a window that never reports a
  // frame.
  property bool introStarted: false
  property bool framed: false
  onGeometryReadyChanged: if (framed) startIntro()
  function startIntro() {
    if (geometryReady && !introStarted && !leaving) { introStarted = true; introFallback.stop(); intro.start() } }
  Connections {
    target: lock.Window.window
    ignoreUnknownSignals: true
    function onFrameSwapped() { if (!lock.introStarted) { lock.framed = true; lock.startIntro() } }
  }
  Timer { id: introFallback; interval: 500; running: true; onTriggered: { lock.framed = true; lock.startIntro() } }
  // Everything moves from the first frame and eases out: no wait, and no slow
  // start that looks like one. The clock leaves once the pill is on its way.
  ParallelAnimation {
    id: intro
    NumberAnimation { target: lock; property: "reveal"; to: 1; duration: lock.hasDesktop ? 420 : 0; easing.type: Easing.OutCubic }
    NumberAnimation { target: lock; property: "dim"; to: 1; duration: 260; easing.type: Easing.OutCubic }
    NumberAnimation { target: lock; property: "settle"; to: 1; duration: 380; easing.type: Easing.OutCubic }
    SequentialAnimation {
      PauseAnimation { duration: 90 }
      ScriptAction { script: lock.flying = true }
      NumberAnimation { target: lock; property: "fly"; to: 1; duration: 420; easing.type: Easing.OutCubic }
    }
  }
  // The unlock hand-off: the host waits for unlockFinished().
  onUnlockPlaybackChanged: if (unlockPlayback) {
    intro.stop()
    // Unlocked by face: let the tick land in the pill before it leaves.
    if (lock.facePhase === "scan" || lock.facePhase === "ok") {
      lock.faceFinished("unlocked")
      faceHold.stop()
      faceOutroPause.start()
    } else {
      lock.startOutro()
    }
  }
  Timer { id: faceOutroPause; interval: 700; onTriggered: lock.startOutro() }
  function startOutro() {
    lock.facePhase = "idle"
    lock.flying = true; lock.leaving = true
    if (lock.hasDesktop) liveIsland.running = true
    outro.start()
  }

  // ----- Face unlock (Glance) -----
  // The spacebar, with nothing typed, asks the service for a scan: the pill
  // grows into the face animation, then ticks and unlocks, or shakes its head
  // and goes back to waiting for the password.
  property bool faceAuthenticating: false   // from the host: a scan is running
  property int faceFailures: 0              // from the host
  property string facePhase: "idle"   // idle | scan | ok | fail
  property string faceShown: "scan"   // what the glyph draws while it fades
  onFacePhaseChanged: if (facePhase !== "idle") faceShown = facePhase
  property real faceT: facePhase === "idle" ? 0 : 1
  Behavior on faceT { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
  // Before any attempt the pill shows a face; after a miss, the padlock.
  readonly property bool faceOffered: faceConfigured && faceFailures === 0 && failedAttempts === 0
  onFaceAuthenticatingChanged: if (faceAuthenticating && !leaving) { faceHold.stop(); facePhase = "scan" }
  onFaceFailuresChanged: if (faceFailures > 0) faceFinished("fail")
  function faceFinished(outcome) {
    if (facePhase !== "scan") return
    facePhase = outcome === "unlocked" ? "ok" : "fail"
    faceHold.interval = facePhase === "ok" ? 1100 : 850
    faceHold.restart()
  }
  Timer { id: faceHold; onTriggered: lock.facePhase = "idle" }
  // The island keeps running under the lock; ask where it is now, so the pill
  // ends on its current shape and the hand-off doesn't jump.
  property var islandLive: null
  Process {
    id: liveIsland
    command: ["omarchy-shell", "caelestia.island", "lockGeometry"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var g = JSON.parse(text)
          lock.islandLive = g && g.w > 4 && g.h > 4 && g.y + g.h > 2 ? g : null
        } catch (e) { lock.islandLive = null }
      }
    }
  }
  SequentialAnimation {
    id: outro
    NumberAnimation { target: lock; property: "fly"; to: 0; duration: 170; easing.type: Easing.InCubic }
    ScriptAction { script: lock.flying = false }
    ParallelAnimation {
      NumberAnimation { target: lock; property: "settle"; to: 0; duration: 180; easing.type: Easing.InOutCubic }
      NumberAnimation { target: lock; property: "dim"; to: 0; duration: 220; easing.type: Easing.OutQuad }
      NumberAnimation { target: lock; property: "reveal"; to: 0; duration: lock.hasDesktop ? 320 : 0; easing.type: Easing.InOutQuad }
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
    // In the background: the grab is on screen meanwhile, and the desktop
    // layers above fade their edges into the grab itself, not into this.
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
  // The digit shapes, as a texture. A ShaderEffectSource with hideSource
  // (rather than a hidden layer) keeps the item live: changes inside a
  // hidden item never ask the window for a new frame, so the rolling digits
  // only moved when something else (typing) happened to repaint.
  ShaderEffectSource {
    id: digitsTex
    anchors.fill: parent
    sourceItem: digits
    hideSource: true
    live: true
    visible: false
  }
  Item {
    id: digits
    anchors.fill: parent
    // Glyph by glyph, at the reference's measurements (cap height 204 px at
    // 1080p, centred on the screen). The "1" and the colon are drawn; the
    // other digits come from the rounded font, thickened a little.
    Row {
      id: big
      anchors.centerIn: parent
      Repeater {
        // One slot per position (not per character), so a slot lives on
        // while its digit changes and can animate the change.
        model: 8
        delegate: Item {
          id: slot
          required property int index
          readonly property string ch: lock.clockChars[index] || ""
          readonly property string next: lock.clockChars[index + 1] || ""
          // Every digit sits in the same fixed slot (the colons in their
          // own), so a narrow 1 never moves the clock sideways; an empty
          // slot (a one-digit hour) folds away, animated.
          property real slotW: ch === "" ? 0 : ch === ":" ? 60 * lock.k : 172 * lock.k
          property real gap: ch === "" || index === 7 ? 0 : (ch === ":" ? 18 : next === ":" ? 20 : 3) * lock.k
          Behavior on slotW { NumberAnimation { duration: 480; easing.type: Easing.InOutCubic } }
          Behavior on gap { NumberAnimation { duration: 480; easing.type: Easing.InOutCubic } }
          width: slotW + gap
          height: 204 * lock.k

          // A change rolls: the old digit rises and fades out, then the new
          // one comes up from below, a touch small, and settles.
          property string shown: ch
          property string prev: ""
          property real t: 1
          // Two phases that never overlap, so the two digits are never on
          // screen together: the old one rises and is gone by 40%, the new
          // one only starts coming up from below after that.
          readonly property real outP: Math.min(1, t / 0.4)
          readonly property real outE: outP * outP
          readonly property real inP: Math.max(0, (t - 0.42) / 0.58)
          readonly property real inE: 1 - Math.pow(1 - inP, 3)
          readonly property real travel: 0.42 * height
          onChChanged: {
            if (ch === shown) return
            prev = shown
            shown = ch
            roll.restart()
          }
          NumberAnimation {
            id: roll
            target: slot; property: "t"; from: 0; to: 1
            duration: 560; easing.type: Easing.Linear
          }
          function glyphFor(c) { return c === "" ? null : c === "1" ? one : c === ":" ? colon : digit }
          Loader {
            id: cur
            x: (slot.slotW - width) / 2
            y: slot.travel * (1 - slot.inE)
            opacity: slot.inP
            scale: 0.88 + 0.12 * slot.inE
            sourceComponent: slot.glyphFor(slot.shown)
            onLoaded: if (item.ch !== undefined) item.ch = Qt.binding(function() { return slot.shown })
          }
          Loader {
            active: slot.t < 1 && slot.prev !== ""
            x: (slot.slotW - width) / 2
            y: -slot.travel * 0.6 * slot.outE
            opacity: 1 - slot.outP
            scale: 1 - 0.1 * slot.outE
            sourceComponent: slot.glyphFor(slot.prev)
            onLoaded: if (item.ch !== undefined) item.ch = Qt.binding(function() { return slot.prev })
          }
        }
      }
    }
  }
  readonly property real thicken: 4.5 * k
  Component {
    id: one
    // Traced from the reference, in its 1080p units: a 58 wide stem, flat on
    // top with a rounded corner, a fully round foot, and a flag sloping up
    // into the stem's top edge with a round end.
    Shape {
      readonly property real u: lock.k
      width: 107 * u; height: 204 * u
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        fillColor: "#ffffff"
        strokeColor: "transparent"
        startX: 49 * lock.k; startY: 68.4 * lock.k
        PathLine { x: 42.6 * lock.k; y: 72.3 * lock.k }
        PathArc { x: 13.4 * lock.k; y: 24.5 * lock.k; radiusX: 28 * lock.k; radiusY: 28 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 38 * lock.k; y: 9.4 * lock.k }
        PathQuad { x: 66 * lock.k; y: 0; controlX: 52 * lock.k; controlY: 0.3 * lock.k }
        PathLine { x: 78 * lock.k; y: 0 }
        PathArc { x: 107 * lock.k; y: 29 * lock.k; radiusX: 29 * lock.k; radiusY: 29 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 107 * lock.k; y: 175 * lock.k }
        PathArc { x: 49 * lock.k; y: 175 * lock.k; radiusX: 29 * lock.k; radiusY: 29 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 49 * lock.k; y: 68.4 * lock.k }
      }
    }
  }
  Component {
    id: colon
    Item {
      width: 60 * lock.k; height: 204 * lock.k
      // Centred on the digits' height: two 60 dots with 34 between them.
      Rectangle { y: 25 * lock.k; width: parent.width; height: width; radius: width / 2; color: "#ffffff" }
      Rectangle { y: 119 * lock.k; width: parent.width; height: width; radius: width / 2; color: "#ffffff" }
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
    // Drawn (all but invisibly) from the start, so the glass and shadow
    // effects are already warm when it flies out; their first frame used to
    // cost a dropped frame mid-morph.
    visible: true
    // Locking: it appears just under the pill at about a seventh of its size.
    // Unlocking: it shrinks into the notch, where the notch's clock takes over.
    // It comes out of (and goes back into) the middle of the pill, wherever
    // the pill is at that moment, fading in so it never shows as a second
    // copy of the notch's time.
    readonly property real fromY: pillBox.y + pillBox.height / 2 - lock.height / 2
    readonly property real fromScale: lock.leaving ? 0.06 : 0.08
    opacity: !lock.flying ? 0.004 : Math.min(1, lock.fly * (lock.leaving ? 4 : 2.5))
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
      source: digitsTex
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
      maskSource: digitsTex
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }

  // ----- Now playing -----
  // A black pill like the notch and the password pill, at the bottom centre:
  // the cover, title and artist in the cream of the pill's dots, rounded
  // controls and a hairline of progress. It rises in with the lock and drops
  // away on unlock; it is only there while something plays (or is paused).
  readonly property var player: {
    var list = Mpris.players.values
    var best = null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p || !p.trackTitle) continue
      if (p.isPlaying) return p
      if (!best) best = p
    }
    return best
  }
  readonly property string symbols: Qt.fontFamilies().indexOf("Material Symbols Rounded") !== -1 ? "Material Symbols Rounded" : ""

  Item {
    id: media
    readonly property real u: lock.k
    readonly property bool present: !!lock.player
    width: 460 * u
    height: 84 * u
    anchors.horizontalCenter: parent.horizontalCenter
    // In from below with the lock, out again on unlock.
    readonly property real show: present ? Math.max(0, lock.settle * (lock.leaving ? lock.fly : 1)) : 0
    y: lock.height - height - 48 * u + (1 - show) * 40 * u
    opacity: show
    visible: opacity > 0.01

    RectangularShadow {
      anchors.fill: parent
      radius: height / 2
      offset.y: 6 * media.u
      blur: 28 * media.u
      color: Qt.rgba(0, 0, 0, 0.45)
    }
    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: "#000000"
    }

    // Cover: round, like everything else here.
    Item {
      id: cover
      x: 14 * media.u
      anchors.verticalCenter: parent.verticalCenter
      width: 56 * media.u; height: width
      Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.rgba(0.9, 0.88, 0.82, 0.12)
      }
      Image {
        id: art
        anchors.fill: parent
        source: lock.player ? lock.player.trackArtUrl || "" : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 160; sourceSize.height: 160
        visible: false
      }
      Rectangle { id: artMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
      MultiEffect {
        anchors.fill: parent
        source: art
        maskEnabled: true
        maskSource: artMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        opacity: art.status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
      }
      Text {
        anchors.centerIn: parent
        visible: art.status !== Image.Ready
        text: "music_note"
        color: lock.cream
        opacity: 0.7
        font.family: lock.symbols
        font.pixelSize: 26 * media.u
      }
    }

    // Title, artist and a hairline of progress.
    Item {
      anchors.left: cover.right
      anchors.leftMargin: 14 * media.u
      anchors.right: controls.left
      anchors.rightMargin: 12 * media.u
      anchors.verticalCenter: parent.verticalCenter
      height: 50 * media.u
      Text {
        id: title
        width: parent.width
        text: lock.player ? lock.player.trackTitle : ""
        elide: Text.ElideRight
        color: lock.cream
        font.family: lock.sans
        font.pixelSize: Math.round(17 * media.u)
        font.weight: Font.DemiBold
      }
      Text {
        anchors.top: title.bottom
        anchors.topMargin: 1 * media.u
        width: parent.width
        text: lock.player ? (lock.player.trackArtist || lock.player.identity || "") : ""
        elide: Text.ElideRight
        color: lock.cream
        opacity: 0.55
        font.family: lock.sans
        font.pixelSize: Math.round(14 * media.u)
        font.weight: Font.Medium
      }
      Rectangle {
        id: track
        anchors.bottom: parent.bottom
        width: parent.width
        height: 3 * media.u
        radius: height / 2
        color: Qt.rgba(0.9, 0.88, 0.82, 0.18)
        visible: !!lock.player
        Rectangle {
          height: parent.height
          radius: height / 2
          color: lock.cream
          // Only drawn once the position has been read from the player
          // itself; until then nothing, never a stale full line.
          readonly property real frac: track.fresh && track.length > 0
            ? Math.max(0, Math.min(1, track.livePos / track.length)) : 0
          width: parent.width * frac
          Behavior on width {
            enabled: track.smooth
            NumberAnimation { duration: 500; easing.type: Easing.Linear }
          }
        }
        // The shell's cached MPRIS position goes stale in a long-running
        // shell (the line showed full until a pause/play refreshed it), so
        // the position is read straight from the player over D-Bus: when
        // the line appears, on play/pause and track changes, and every few
        // seconds; in between it counts forward locally while playing.
        property bool fresh: false
        property bool smooth: false
        property real basePos: 0      // seconds, as read
        property real length: 0       // seconds, as read
        property double baseAt: 0     // when it was read
        property double tick: Date.now()
        readonly property real livePos: basePos
          + (lock.player && lock.player.isPlaying ? Math.max(0, (tick - baseAt) / 1000) * (lock.player.rate || 1) : 0)
        Process {
          id: posQuery
          stdout: StdioCollector {
            onStreamFinished: {
              // Line 1: the Position property; line 2: Metadata as JSON.
              var lines = String(text).split("\n")
              var m = /x\s+(-?\d+)/.exec(lines[0] || "")
              if (!m) return
              var pos = Number(m[1]) / 1e6
              try {
                var md = JSON.parse(lines[1] || "{}").data || {}
                var len = md["mpris:length"] ? Number(md["mpris:length"].data) / 1e6 : 0
                track.length = len > 0 ? len : (lock.player ? lock.player.length : 0)
              } catch (e) { track.length = lock.player ? lock.player.length : 0 }
              var prev = track.fresh ? track.livePos : -1
              track.smooth = track.fresh && Math.abs(pos - prev) < 2
              track.basePos = pos
              track.baseAt = Date.now()
              track.tick = track.baseAt
              track.fresh = true
            }
          }
        }
        function refresh() {
          if (!lock.player || !lock.player.dbusName) { fresh = false; return }
          if (posQuery.running) return
          posQuery.command = ["bash", "-c",
            'busctl --user get-property "$1" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player Position; ' +
            'busctl --user --json=short get-property "$1" /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player Metadata',
            "_", String(lock.player.dbusName)]
          posQuery.running = true
        }
        Connections {
          target: lock
          function onPlayerChanged() { track.fresh = false; track.refresh() }
        }
        Connections {
          target: lock.player
          ignoreUnknownSignals: true
          function onTrackTitleChanged() { track.fresh = false; track.refresh() }
          function onIsPlayingChanged() { track.refresh() }
        }
        onVisibleChanged: if (visible) refresh()
        Component.onCompleted: refresh()
        // Count forward between reads; re-read every few seconds.
        Timer {
          interval: 500; repeat: true
          running: media.visible && !!lock.player && lock.player.isPlaying && lock.videoPlaying
          onTriggered: track.tick = Date.now()
        }
        Timer {
          interval: 4000; repeat: true; triggeredOnStart: true
          running: media.visible && !!lock.player && lock.videoPlaying
          onTriggered: track.refresh()
        }
      }
    }

    // Previous, play/pause, next.
    Row {
      id: controls
      anchors.right: parent.right
      anchors.rightMargin: 16 * media.u
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2 * media.u
      Repeater {
        model: [
          { glyph: "skip_previous", act: "prev", size: 26 },
          { glyph: lock.player && lock.player.isPlaying ? "pause" : "play_arrow", act: "play", size: 34 },
          { glyph: "skip_next", act: "next", size: 26 }
        ]
        delegate: Item {
          id: button
          required property var modelData
          width: 48 * media.u; height: 48 * media.u
          Rectangle {
            anchors.centerIn: parent
            width: parent.width; height: width; radius: width / 2
            color: lock.cream
            opacity: tap.pressed ? 0.16 : tap.containsMouse ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
          }
          // Solid, rounded glyphs drawn here (a rounded triangle is a
          // triangle with a fat round-joined outline in the same colour).
          Item {
            id: glyph
            anchors.centerIn: parent
            readonly property real g: button.modelData.size * media.u
            readonly property real r: 2.2 * media.u
            width: g; height: g
            scale: tap.pressed ? 0.86 : 1
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
            // play
            Shape {
              anchors.fill: parent
              visible: button.modelData.glyph === "play_arrow"
              preferredRendererType: Shape.CurveRenderer
              ShapePath {
                fillColor: lock.cream; strokeColor: lock.cream
                strokeWidth: glyph.r * 2; joinStyle: ShapePath.RoundJoin
                startX: glyph.g * 0.34; startY: glyph.g * 0.24
                PathLine { x: glyph.g * 0.76; y: glyph.g * 0.5 }
                PathLine { x: glyph.g * 0.34; y: glyph.g * 0.76 }
                PathLine { x: glyph.g * 0.34; y: glyph.g * 0.24 }
              }
            }
            // pause
            Repeater {
              model: button.modelData.glyph === "pause" ? 2 : 0
              delegate: Rectangle {
                required property int index
                x: glyph.g * (index === 0 ? 0.3 : 0.56); y: glyph.g * 0.24
                width: glyph.g * 0.14; height: glyph.g * 0.52
                radius: width / 2
                color: lock.cream
              }
            }
            // previous / next: a triangle and a bar
            Shape {
              anchors.fill: parent
              visible: button.modelData.act !== "play"
              preferredRendererType: Shape.CurveRenderer
              transform: Scale { origin.x: glyph.g / 2; xScale: button.modelData.act === "prev" ? -1 : 1 }
              ShapePath {
                fillColor: lock.cream; strokeColor: lock.cream
                strokeWidth: glyph.r * 2; joinStyle: ShapePath.RoundJoin
                startX: glyph.g * 0.3; startY: glyph.g * 0.3
                PathLine { x: glyph.g * 0.6; y: glyph.g * 0.5 }
                PathLine { x: glyph.g * 0.3; y: glyph.g * 0.7 }
                PathLine { x: glyph.g * 0.3; y: glyph.g * 0.3 }
              }
            }
            Rectangle {
              visible: button.modelData.act !== "play"
              x: button.modelData.act === "prev" ? glyph.g * 0.24 : glyph.g * 0.66
              y: glyph.g * 0.27
              width: glyph.g * 0.1; height: glyph.g * 0.46
              radius: width / 2
              color: lock.cream
            }
          }
          MouseArea {
            id: tap
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              var p = lock.player
              if (p) {
                if (button.modelData.act === "play") p.togglePlaying()
                else if (button.modelData.act === "next") p.next()
                else p.previous()
              }
              lock.forcePasswordFocus()
            }
          }
        }
      }
    }
  }

  // ----- The desktop, going away -----
  // Under the pill, so the notch in the grab and the real one line up.
  Image {
    id: desktopShot
    anchors.fill: parent
    // Shared with the lock surface, which shows the same grab until this
    // design has drawn; every lock's grab has its own name.
    source: lock.desktopPath ? lock.fileUrl(lock.desktopPath, -1) : ""
    asynchronous: false
    cache: true
    visible: false
  }
  // The grab with the island painted over by the wallpaper behind it: the
  // pill above stands in for the island, and blurring the grabbed one left a
  // soft dark copy of it around the pill.
  Item {
    id: desktopClean
    anchors.fill: parent
    visible: false
    Image { anchors.fill: parent; source: desktopShot.source; cache: true; asynchronous: false }
    // Covered with the strip of desktop just below it, flipped, which is
    // in the same grab and so there from the first frame (the wallpaper
    // loads in the background and wasn't, for the first few frames).
    Image {
      readonly property var g: lock.islandShot
      readonly property real pad: 16
      readonly property real px: desktopShot.implicitWidth / Math.max(1, lock.width)
      visible: g !== null
      x: g ? g.x - pad : 0; y: g ? Math.max(0, g.y) - pad : 0
      width: g ? g.w + 2 * pad : 0; height: g ? g.h + 2 * pad : 0
      source: g ? desktopShot.source : ""
      sourceClipRect: g ? Qt.rect(Math.max(0, Math.round(x * px)), Math.round((y + height) * px),
        Math.round(width * px), Math.round(height * px)) : Qt.rect(0, 0, 0, 0)
      mirrorVertically: true
      fillMode: Image.Stretch
      asynchronous: false
      cache: true
    }
  }
  // The blur fades to transparent at the screen edges; underneath, the same
  // desktop unblurred, so those edges fade into it and not into black.
  ShaderEffectSource {
    anchors.fill: parent
    sourceItem: desktopClean
    visible: lock.hasDesktop && opacity > 0
    opacity: Math.max(0, 1 - lock.reveal * 1.25)
    scale: 1 + 0.035 * lock.reveal
  }
  MultiEffect {
    anchors.fill: parent
    source: desktopClean
    visible: lock.hasDesktop && opacity > 0
    opacity: 1 - lock.reveal
    scale: 1 + 0.035 * lock.reveal
    autoPaddingEnabled: false
    blurEnabled: true
    blurMax: 64
    blur: Math.min(1, lock.reveal * 1.6)
  }

  // ----- The pill -----
  // Starts as the Island's notch (its size, its clock, square on top), drops
  // into a 51x32 pill with a padlock; every character adds a 6 px dot and
  // 12 px of width.
  // Everything in the pill is drawn this much larger than the reference.
  readonly property real pk: k * 1.4
  readonly property real pillY1: 42 * k
  readonly property real pillH1: 32 * pk
  readonly property real lockedW: (Math.max(51, 24 + 12 * lock.dotCount) * (1 - lock.merge) + 51 * lock.merge) * pk

  TextMetrics {
    id: notchMetrics
    font.family: lock.islandFont
    font.pixelSize: lock.islandTextPx
    font.weight: Font.DemiBold
    font.letterSpacing: lock.islandFont === "Adwaita Sans" ? lock.islandTextPx * (-0.0223 + 0.185 * Math.exp(-0.1745 * lock.islandTextPx)) : 0
    font.features: { "tnum": 1, "case": 1 }
    text: lock.notchText
  }

  LockInput {
    id: field
    lock: lock
    Keys.onSpacePressed: function(event) {
      // With nothing typed, space means "look at me"; otherwise it's typed.
      var ask = lock.faceConfigured && lock.passwordText.length === 0 && !lock.authenticatingPassword && !lock.leaving && lock.facePhase !== "scan"
      event.accepted = ask || lock.facePhase === "scan"
      if (ask && !event.isAutoRepeat) { lock.wakeRequested(); lock.faceRequested() }
    }
    x: -1000; width: 10; height: 10
    opacity: 0
    cursorDelegate: Item {}
  }

  Item {
    id: pillBox
    visible: lock.geometryReady
    readonly property real s: lock.settle
    // Grows a little with the first dot, and back when it is empty again.
    readonly property real grow: Math.max(0, Math.min(1, lock.dotCount)) * (1 - lock.merge)
    readonly property real baseW: lock.startW + (lock.lockedW + 12 * lock.pk * grow - lock.startW) * s
    readonly property real baseH: lock.startH + (lock.pillH1 + 8 * lock.pk * grow - lock.startH) * s
    // During a face scan: a rounded square around the animation.
    width: baseW + (110 * lock.pk - baseW) * lock.faceT
    height: baseH + (84 * lock.pk - baseH) * lock.faceT
    x: (lock.width - width) / 2 + nudge.x
    // The top edge stays put; it grows downwards and sideways.
    y: lock.startY + (lock.pillY1 - lock.startY) * s

    QtObject { id: nudge; property real x: 0 }
    SequentialAnimation {
      id: shake
      NumberAnimation { target: nudge; property: "x"; from: 0; to: -12 * lock.pk; duration: 50; easing.type: Easing.InOutSine }
      NumberAnimation { target: nudge; property: "x"; from: -12 * lock.pk; to: 10 * lock.pk; duration: 70; easing.type: Easing.InOutSine }
      NumberAnimation { target: nudge; property: "x"; from: 10 * lock.pk; to: -6 * lock.pk; duration: 60; easing.type: Easing.InOutSine }
      NumberAnimation { target: nudge; property: "x"; from: -6 * lock.pk; to: 3 * lock.pk; duration: 50; easing.type: Easing.InOutSine }
      NumberAnimation { target: nudge; property: "x"; from: 3 * lock.pk; to: 0; duration: 40; easing.type: Easing.InOutSine }
    }
    Connections {
      target: lock
      function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shake.restart() }
    }

    Rectangle {
      id: pill
      anchors.fill: parent
      color: "#000000"
      // Square on top while it is the notch, round all over as the pill.
      readonly property real faceR: 31 * lock.pk
      topLeftRadius: (lock.startTop + (height / 2 - lock.startTop) * pillBox.s) * (1 - lock.faceT) + faceR * lock.faceT
      topRightRadius: topLeftRadius
      bottomLeftRadius: (lock.startBottom + (height / 2 - lock.startBottom) * pillBox.s) * (1 - lock.faceT) + faceR * lock.faceT
      bottomRightRadius: bottomLeftRadius
    }

    // What the island showed when locking, cut from the desktop grab.
    Item {
      id: shotContent
      visible: lock.fromShot && !lock.leaving && opacity > 0.001
      anchors.centerIn: parent
      width: lock.islandShot ? lock.islandShot.w : 0; height: lock.islandShot ? lock.islandShot.h : 0
      readonly property real f: Math.min(1, pillBox.s * 3)
      opacity: 1 - f * f * (3 - 2 * f)
      scale: Math.min(1, pillBox.width / Math.max(1, width), pillBox.height / Math.max(1, height))
      Image {
        id: shotCrop
        anchors.fill: parent
        visible: false
        readonly property real px: desktopShot.implicitWidth / Math.max(1, lock.width)
        source: lock.fromShot ? desktopShot.source : ""
        asynchronous: false
        cache: false
        sourceClipRect: lock.fromShot ? Qt.rect(Math.round(lock.islandShot.x * px), Math.max(0, Math.round(lock.islandShot.y * px)),
          Math.round(lock.islandShot.w * px), Math.round(lock.islandShot.h * px)) : Qt.rect(0, 0, 0, 0)
      }
      Rectangle {
        id: shotMask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        color: "white"
        topLeftRadius: lock.islandShot ? lock.islandShot.top : 0; topRightRadius: topLeftRadius
        bottomLeftRadius: lock.islandShot ? lock.islandShot.bottom : 0; bottomRightRadius: bottomLeftRadius
      }
      MultiEffect {
        anchors.fill: parent
        source: shotCrop
        maskEnabled: true
        maskSource: shotMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }
    }

    // The notch's clock, exactly as the Island draws it.
    Text {
      id: restLabel
      anchors.centerIn: parent
      text: lock.notchText
      color: "#e6e6e6"
      readonly property real f: Math.min(1, pillBox.s * 3)
      opacity: (lock.leaving ? lock.endsAtRest : !lock.fromShot) ? 1 - f * f * (3 - 2 * f) : 0
      visible: opacity > 0.001
      scale: lock.ui * (1 - 0.25 * f)
      font: notchMetrics.font
    }

    // Locked, nothing typed: a padlock, which shrinks away at the first key.
    Shape {
      id: padlock
      anchors.centerIn: parent
      width: 11 * lock.pk; height: 13 * lock.pk
      property real shown: lock.typed === 0 && !lock.authenticatingPassword && !lock.leaving && lock.facePhase === "idle" && !lock.faceOffered && lock.dotCount < 0.35 ? 1 : 0
      Behavior on shown { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
      readonly property real r: Math.max(0, Math.min(1, (pillBox.s - 0.45) / 0.55))
      readonly property real re: r * r * (3 - 2 * r)
      opacity: shown * re
      visible: opacity > 0.001
      scale: (0.4 + 0.6 * shown) * (0.5 + 0.5 * re)
      preferredRendererType: Shape.CurveRenderer
      readonly property real sw: 1.3 * lock.pk
      ShapePath {
        strokeColor: lock.cream
        strokeWidth: padlock.sw
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        startX: 2.6 * lock.pk; startY: 6 * lock.pk
        PathLine { x: 2.6 * lock.pk; y: 3.9 * lock.pk }
        PathArc { x: 8.4 * lock.pk; y: 3.9 * lock.pk; radiusX: 2.9 * lock.pk; radiusY: 2.9 * lock.pk }
        PathLine { x: 8.4 * lock.pk; y: 6 * lock.pk }
      }
      ShapePath {
        strokeColor: lock.cream
        strokeWidth: padlock.sw
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin
        PathRectangle { x: 0.65 * lock.pk; y: 6 * lock.pk; width: 9.7 * lock.pk; height: 6.4 * lock.pk; radius: 1.6 * lock.pk }
      }
      Rectangle {
        x: 4.6 * lock.pk; y: 8.3 * lock.pk
        width: 1.8 * lock.pk; height: width; radius: width / 2
        color: lock.cream
      }
    }

    // Waiting: a small face where the padlock would be (press space).
    FaceGlyph {
      anchors.centerIn: parent
      width: 17 * lock.pk; height: 17 * lock.pk
      ink: lock.cream
      property real shown: lock.typed === 0 && !lock.authenticatingPassword && !lock.leaving && lock.facePhase === "idle" && lock.faceOffered && lock.dotCount < 0.35 ? 1 : 0
      Behavior on shown { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
      readonly property real r: Math.max(0, Math.min(1, (pillBox.s - 0.45) / 0.55))
      readonly property real re: r * r * (3 - 2 * r)
      opacity: shown * re
      visible: opacity > 0.001
      scale: (0.4 + 0.6 * shown) * (0.5 + 0.5 * re)
    }
    FaceGlyph {
      anchors.centerIn: parent
      width: 56 * lock.pk; height: 56 * lock.pk
      mode: lock.faceShown
      opacity: lock.faceT
      visible: opacity > 0.01
      scale: 0.6 + 0.4 * lock.faceT
    }

    // The dots. Each new one buds off the end of the row and slides out to its
    // place while the others make room; deleting sinks it back in. On submit
    // they draw together into one, which breathes while the password is
    // checked, and melts away if it was wrong.
    Item {
      id: dotRow
      anchors.fill: parent
      opacity: lock.leaving || lock.facePhase !== "idle" ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.InOutSine } }
      Repeater {
        model: 40
        delegate: Rectangle {
          required property int index
          // How much of this dot there is yet.
          readonly property real p: Math.max(0, Math.min(1, lock.dotCount - index))
          readonly property real pitch: (12 + 1.5 * pillBox.grow) * lock.pk
          readonly property real d: (6 + pillBox.grow) * lock.pk
          // Its place in the centred row, in pitches from the middle.
          readonly property real slot: Math.max(0, Math.min(index, lock.dotCount - 1)) - (Math.max(1, lock.dotCount) - 1) / 2
          visible: p > 0.001
          width: d; height: d; radius: d / 2
          color: lock.cream
          x: dotRow.width / 2 + slot * pitch * (1 - lock.merge) - d / 2
          y: (dotRow.height - d) / 2
          scale: p * (1 + 0.75 * lock.pulse * lock.merge)
          opacity: Math.min(1, p * 1.8)
        }
      }
    }
  }
}
