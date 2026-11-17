import QtQuick
import Quickshell.Io

// Resting island decoration: the Claude logo left of the clock and the
// ChatGPT (Codex) logo right of it, each inside a ring showing how much of the
// usage limit is left. Reads the records Omarchy's agent collectors keep.
Item {
  id: rings
  required property var host
  required property var clock      // the clock label, to sit either side of it
  property bool shown: false

  readonly property real ringSize: 26
  readonly property real gap: 20
  property var claudeRecord: null
  property var codexRecord: null
  readonly property string usageDir: host.home + "/.local/state/omarchy/agents/usage"

  // Fraction left (0-1) of the 5-hour window, or -1 with no reading.
  function fractionLeft(record) {
    var limits = record && record.limits ? record.limits : []
    for (var i = 0; i < limits.length; i++) {
      var label = String(limits[i].label || "")
      var p = Number(limits[i].percent)
      if (/5.?h|session/i.test(label) && !isNaN(p)) return Math.max(0, Math.min(1, 1 - p))
    }
    return -1
  }
  readonly property real claudeLeft: fractionLeft(claudeRecord)
  readonly property real codexLeft: fractionLeft(codexRecord)
  readonly property bool hasClaude: claudeLeft >= 0
  readonly property bool hasCodex: codexLeft >= 0
  // How much wider than a bare clock the resting island has to be.
  readonly property real extra: (hasClaude || hasCodex) ? 2 * (ringSize + gap) : 0

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { MotionAnimation { theme: rings.host.theme; pace: rings.shown ? "fade" : "exit"; curve: "fade" } }

  FileView {
    path: rings.usageDir + "/claude.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { rings.claudeRecord = JSON.parse(text()) } catch (e) {} }
    onFileChanged: reload()
  }
  FileView {
    path: rings.usageDir + "/codex.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { rings.codexRecord = JSON.parse(text()) } catch (e) {} }
    onFileChanged: reload()
  }
  // Keeps the records current without the control center open.
  Process { id: updater; command: ["omarchy-agent-usage-update", "claude", "codex"] }
  Timer {
    interval: 15 * 60 * 1000; running: true; repeat: true; triggeredOnStart: false
    onTriggered: if (!updater.running) updater.running = true
  }

  function colorFor(f) { return f > 0.4 ? "#34c759" : (f > 0.15 ? "#ff9f0a" : "#ff453a") }

  component Ring: Item {
    id: ring
    property real fraction: 0
    property url logo
    width: rings.ringSize; height: rings.ringSize
    anchors.verticalCenter: parent.verticalCenter
    onFractionChanged: canvas.requestPaint()
    Component.onCompleted: canvas.requestPaint()
    Canvas {
      id: canvas
      anchors.fill: parent
      antialiasing: true
      onWidthChanged: requestPaint()
      onAvailableChanged: if (available) requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var c = width / 2, r = c - 1.5
        ctx.lineWidth = 2.5
        ctx.lineCap = "round"
        ctx.strokeStyle = "rgba(255,255,255,0.18)"
        ctx.beginPath(); ctx.arc(c, c, r, 0, Math.PI * 2); ctx.stroke()
        if (ring.fraction > 0.005) {
          ctx.strokeStyle = rings.colorFor(ring.fraction)
          ctx.beginPath()
          ctx.arc(c, c, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * ring.fraction)
          ctx.stroke()
        }
      }
    }
    Image {
      anchors.centerIn: parent
      width: parent.width - 10; height: width
      source: ring.logo
      sourceSize: Qt.size(48, 48)
      smooth: true
      mipmap: true
    }
  }

  Ring {
    visible: rings.hasClaude
    fraction: rings.claudeLeft
    logo: Qt.resolvedUrl("usage-claude.svg")
    x: rings.clock.x - rings.gap - width
  }
  Ring {
    visible: rings.hasCodex
    fraction: rings.codexLeft
    logo: Qt.resolvedUrl("usage-openai.svg")
    x: rings.clock.x + rings.clock.width + rings.gap
  }
}
