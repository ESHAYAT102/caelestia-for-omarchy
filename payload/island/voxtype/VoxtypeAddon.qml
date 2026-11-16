import QtQuick
import Quickshell.Io
import ".."

// Voxtype (push-to-talk dictation) on the island: while it listens the island
// holds a pill with a red recording dot, a live-looking level and the length;
// while it transcribes, the same pill with a spinner. Clicking it while
// recording stops and transcribes (the same as SUPER + X again).
//
// State comes from `voxtype status --follow --format json`, which prints a
// line on every change (class: idle | recording | transcribing).
// Installed into Island's addons/voxtype by caelestia-mode island.
Addon {
  id: voxAddon
  pill: Component { VoxtypePill { vox: voxAddon } }
  ongoing: phase !== "idle"
  pillWidth: 310
  // Recording must show even where the island hides itself (see patch-island.py).
  readonly property bool revealIsland: true
  function pillClicked() { if (phase === "recording") control("toggle") }

  // idle | recording | transcribing
  property string phase: "idle"
  property double startedAt: 0
  property double now: Date.now()
  readonly property double elapsed: startedAt > 0 ? Math.max(0, now - startedAt) : 0

  Timer {
    interval: 250
    repeat: true
    running: voxAddon.phase === "recording"
    onTriggered: voxAddon.now = Date.now()
  }

  function timeText(ms) {
    var s = Math.floor(ms / 1000), m = Math.floor(s / 60)
    s = s % 60
    return m + ":" + (s < 10 ? "0" + s : s)
  }

  function handle(line) {
    var cls = ""
    try { cls = JSON.parse(line)["class"] || "" } catch (e) { return }
    if (cls === "recording") {
      if (phase !== "recording") { startedAt = Date.now(); now = startedAt }
      phase = "recording"
    } else if (cls === "transcribing") {
      phase = "transcribing"
    } else if (cls === "idle") {
      phase = "idle"
      startedAt = 0
    }
  }

  Process {
    id: follower
    running: true
    command: ["voxtype", "status", "--follow", "--format", "json"]
    stdout: SplitParser { onRead: function(line) { voxAddon.handle(line) } }
    // The daemon restarting ends the stream: pick it up again.
    onRunningChanged: if (!running) { voxAddon.phase = "idle"; restart.restart() }
  }
  Timer { id: restart; interval: 3000; onTriggered: follower.running = true }

  Process { id: controller }
  function control(action) {
    controller.command = ["voxtype", "record", action]
    controller.running = true
  }
}
