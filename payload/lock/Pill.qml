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

  // The Island's own settings, so the lock starts from the notch exactly as
  // it sits on the desktop (its clock, its font, notch or floating).
  property var island: ({})
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/island.json"
    printErrors: false
    onLoaded: { try { lock.island = JSON.parse(text()) } catch (e) { lock.island = ({}) } }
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
  readonly property real notchW: (100 + Math.max(0, Math.ceil(notchMetrics.advanceWidth) + 56 - 100) + 45) * ui
  readonly property real notchRadius: lock.notch ? Math.min(notchH / 2, 16 * ui) : notchH / 2

  // Timed off the reference at 60 fps:
  //   0-150 ms   the wallpaper dims
  //   ~190 ms    the time leaves the notch, which drops into the pill (~140 ms)
  //   210-430 ms the clock grows from just under the pill to the middle
  // Unlock (also off the reference): the dots grey and drift off as the pill
  // shrinks, the clock flies up into it, and it rises back into the notch.
  property real dim: 0      // 0 = desktop, 1 = dimmed
  property real settle: 0   // 0 = the notch, 1 = the locked pill
  property real fly: 0      // 0 = at the pill, 1 = big in the middle
  property bool flying: false
  property bool leaving: false
  Component.onCompleted: intro.start()
  SequentialAnimation {
    id: intro
    PauseAnimation { duration: 40 }
    NumberAnimation { target: lock; property: "dim"; to: 1; duration: 150; easing.type: Easing.OutQuad }
    ParallelAnimation {
      NumberAnimation { target: lock; property: "settle"; to: 1; duration: 160; easing.type: Easing.OutCubic }
      SequentialAnimation {
        PauseAnimation { duration: 20 }
        ScriptAction { script: lock.flying = true }
        NumberAnimation { target: lock; property: "fly"; to: 1; duration: 220; easing.type: Easing.OutCubic }
      }
    }
  }
  // The unlock hand-off: the host waits for unlockFinished().
  onUnlockPlaybackChanged: if (unlockPlayback) { intro.stop(); lock.flying = true; lock.leaving = true; outro.start() }
  SequentialAnimation {
    id: outro
    NumberAnimation { target: lock; property: "fly"; to: 0; duration: 170; easing.type: Easing.InCubic }
    ScriptAction { script: lock.flying = false }
    ParallelAnimation {
      NumberAnimation { target: lock; property: "settle"; to: 0; duration: 180; easing.type: Easing.InOutCubic }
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
        startX: 49 * lock.k; startY: 54.2 * lock.k
        PathLine { x: 33.5 * lock.k; y: 63.7 * lock.k }
        PathArc { x: 10.5 * lock.k; y: 26.3 * lock.k; radiusX: 22 * lock.k; radiusY: 22 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 38 * lock.k; y: 9.4 * lock.k }
        PathQuad { x: 66 * lock.k; y: 0; controlX: 52 * lock.k; controlY: 0.3 * lock.k }
        PathLine { x: 78 * lock.k; y: 0 }
        PathArc { x: 107 * lock.k; y: 29 * lock.k; radiusX: 29 * lock.k; radiusY: 29 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 107 * lock.k; y: 175 * lock.k }
        PathArc { x: 49 * lock.k; y: 175 * lock.k; radiusX: 29 * lock.k; radiusY: 29 * lock.k; direction: PathArc.Clockwise }
        PathLine { x: 49 * lock.k; y: 54.2 * lock.k }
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
    visible: lock.flying
    // Locking: it appears just under the pill at about a seventh of its size.
    // Unlocking: it shrinks into the notch, where the notch's clock takes over.
    readonly property real fromY: lock.leaving ? lock.notchY + lock.notchH / 2 - lock.height / 2 : 88 * lock.k - lock.height / 2
    readonly property real fromScale: lock.leaving ? 0.06 : 0.15
    opacity: lock.leaving ? Math.min(1, lock.fly * 4) : 1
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

  // ----- The pill -----
  // Starts as the Island's notch (its size, its clock, square on top), drops
  // into a 51x32 pill with a padlock; every character adds a 6 px dot and
  // 12 px of width.
  readonly property real pillY1: 42 * k
  readonly property real pillH1: 32 * k
  readonly property real lockedW: Math.max(51, (lock.authenticatingPassword || lock.leaving) ? 51 : 24 + 12 * Math.min(lock.typed, 40)) * k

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
    x: -1000; width: 10; height: 10
    opacity: 0
    cursorDelegate: Item {}
  }

  Item {
    id: pillBox
    property real lockedWidth: lock.lockedW
    Behavior on lockedWidth { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
    readonly property real s: lock.settle
    // Grows a little once you start typing, and back when it is empty again.
    property real grow: lock.typed > 0 && !lock.authenticatingPassword && !lock.leaving ? 1 : 0
    Behavior on grow { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
    width: lock.notchW + (pillBox.lockedWidth + 12 * lock.k * grow - lock.notchW) * s
    height: lock.notchH + (lock.pillH1 + 8 * lock.k * grow - lock.notchH) * s
    x: (lock.width - width) / 2 + nudge.x
    // The top edge stays put; it grows downwards and sideways.
    y: lock.notchY + (lock.pillY1 - lock.notchY) * s

    QtObject { id: nudge; property real x: 0 }
    SequentialAnimation {
      id: shake
      NumberAnimation { target: nudge; property: "x"; from: 0; to: -12 * lock.k; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: -12 * lock.k; to: 10 * lock.k; duration: 70 }
      NumberAnimation { target: nudge; property: "x"; from: 10 * lock.k; to: -6 * lock.k; duration: 60 }
      NumberAnimation { target: nudge; property: "x"; from: -6 * lock.k; to: 3 * lock.k; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: 3 * lock.k; to: 0; duration: 40 }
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
      color: Qt.rgba(0, 0, 0, 0.45 * pillBox.s)
    }
    Rectangle {
      id: pill
      anchors.fill: parent
      color: "#000000"
      // Square on top while it is the notch, round all over as the pill.
      topLeftRadius: (lock.notch ? 0 : lock.notchRadius) + (height / 2 - (lock.notch ? 0 : lock.notchRadius)) * pillBox.s
      topRightRadius: topLeftRadius
      bottomLeftRadius: lock.notchRadius + (height / 2 - lock.notchRadius) * pillBox.s
      bottomRightRadius: bottomLeftRadius
    }

    // The notch's clock, exactly as the Island draws it.
    Text {
      id: restLabel
      anchors.centerIn: parent
      text: lock.notchText
      color: "#e6e6e6"
      opacity: lock.flying ? 0 : Math.max(0, 1 - pillBox.s * 3)
      visible: opacity > 0
      scale: lock.ui
      font: notchMetrics.font
    }

    // Locked, nothing typed: a padlock, which shrinks away at the first key.
    Shape {
      id: padlock
      anchors.centerIn: parent
      width: 11 * lock.k; height: 13 * lock.k
      readonly property bool on: lock.typed === 0 && !lock.authenticatingPassword && !lock.leaving && pillBox.s > 0.6
      opacity: on ? 1 : 0
      scale: on ? 1 : 0.4
      Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
      Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
      preferredRendererType: Shape.CurveRenderer
      readonly property real sw: 1.3 * lock.k
      ShapePath {
        strokeColor: lock.cream
        strokeWidth: padlock.sw
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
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
        PathRectangle { x: 0.65 * lock.k; y: 6 * lock.k; width: 9.7 * lock.k; height: 6.4 * lock.k; radius: 1.6 * lock.k }
      }
      Rectangle {
        x: 4.6 * lock.k; y: 8.3 * lock.k
        width: 1.8 * lock.k; height: width; radius: width / 2
        color: lock.cream
      }
    }

    // The dots. Every slot exists, so a new dot grows in from small and dim
    // while the others glide over to keep the row centred; on submit they
    // grey and drift off to the right as the pill closes behind them.
    Item {
      id: dotRow
      anchors.fill: parent
      readonly property int n: Math.min(lock.typed, 40)
      readonly property bool closing: lock.authenticatingPassword || lock.leaving
      property real drift: closing ? 26 * lock.k : 0
      Behavior on drift { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
      opacity: closing ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.InQuad } }
      Repeater {
        model: 40
        delegate: Rectangle {
          id: dot
          required property int index
          readonly property bool on: index < dotRow.n
          readonly property real pitch: (12 + 1.5 * pillBox.grow) * lock.k
          readonly property real d: (6 + pillBox.grow) * lock.k
          width: d; height: d; radius: d / 2
          color: lock.cream
          y: (dotRow.height - d) / 2
          // Slot position in a centred row of n dots; a dot leaving stays
          // where the row's end was.
          property real slotX: dotRow.width / 2 - (Math.max(dotRow.n, index + 1) - 1) * pitch / 2 + index * pitch - d / 2
          x: slotX + dotRow.drift
          Behavior on slotX { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
          opacity: on ? 1 : 0
          scale: on ? 1 : 0.3
          Behavior on opacity { NumberAnimation { duration: dot.on ? 110 : 90; easing.type: Easing.OutQuad } }
          Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
      }
    }
  }
}
