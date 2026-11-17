import QtQuick
import "../addons/agents"

// Clawd living on the resting island, left of the clock, just for fun: it
// strolls up and down its patch, ponders, waves, hops and takes a breather,
// each for a few seconds, picked at random. A click makes it hop.
Item {
  id: root
  required property var host
  required property var clock      // the clock label, to sit left of it
  property bool shown: false

  readonly property real patch: 44       // the strip it lives in
  readonly property real gap: 8
  readonly property real unit: 1
  // How much wider than a bare clock the resting island has to be (both
  // sides, so the clock stays in the middle).
  readonly property real extra: 2 * (patch + gap - 10)

  opacity: shown ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { MotionAnimation { theme: root.host.theme; pace: root.shown ? "fade" : "exit"; curve: "fade" } }

  property string mood: "rest"
  property int dir: 1
  property real walkX: 0
  readonly property real walkMax: patch - 24 * unit

  function pick() {
    var r = Math.random()
    var next = r < 0.34 ? "walk" : r < 0.62 ? "think" : r < 0.78 ? "rest" : r < 0.9 ? "wave" : "done"
    // No same thing twice in a row, except resting.
    if (next === mood && next !== "rest") return pick()
    mood = ""          // retriggers hop and wave when they come round again
    mood = next
    if (next === "walk") dir = walkX >= walkMax - 1 ? -1 : walkX <= 1 ? 1 : (Math.random() < 0.5 ? -1 : 1)
    actTimer.interval = next === "walk" ? 3000 + Math.random() * 3000
      : next === "done" ? 1400
      : next === "wave" ? 1800 + Math.random() * 1200
      : 2400 + Math.random() * 2400
    actTimer.restart()
  }
  Timer { id: actTimer; running: root.shown; onTriggered: root.pick() }
  onShownChanged: if (shown) pick()

  // Walking: a step each frame of the mascot's own 150 ms clock.
  Timer {
    interval: 150
    repeat: true
    running: root.shown && root.mood === "walk"
    onTriggered: {
      var next = root.walkX + root.dir * 2 * root.unit
      if (next >= root.walkMax) { next = root.walkMax; root.dir = -1 }
      else if (next <= 0) { next = 0; root.dir = 1 }
      root.walkX = next
    }
  }

  Item {
    x: root.clock.x - root.gap - root.patch
    width: root.patch
    height: parent.height
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: { root.mood = ""; root.mood = "done"; actTimer.interval = 1400; actTimer.restart() }
    }
    AgentsMascot {
      id: clawd
      x: Math.round(root.walkX)
      y: Math.round((parent.height - height) / 2) + 1
      unit: root.unit
      color: "#d97757"
      mood: root.mood || "rest"
      running: root.shown
    }
  }
}
