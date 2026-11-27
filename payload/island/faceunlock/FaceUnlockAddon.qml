import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Face unlock (Glance) on the island: while glanced scans, for sudo or the
// lock screen, the island holds the face animation, then a tick or a head
// shake. A failed scan hands over to the password prompt.
//
// It only watches: a scan has started when glanced writes its preview frame
// (the picture is never opened), and its result is the daemon's "scan:" log
// line. Installed into Island's addons/faceunlock by caelestia-mode island.
Addon {
  id: faceAddon
  pill: Component { FaceUnlockPill { face: faceAddon } }
  ongoing: phase !== "idle"
  // Ahead of other activities, filling the island.
  pillAsks: true
  pillWidth: 124
  pillHeight: 108
  pillRadius: 40
  readonly property bool revealIsland: true
  function pillClicked() {}

  property string phase: "idle"   // idle | scan | ok | fail
  property double endedAt: 0

  // While the screen is locked the lock design shows the scan itself, and the
  // island underneath stays as it is, for the unlock to land on.
  function started() {
    // A frame event can trail the result by a moment.
    if (phase === "scan" || lockCheck.running || Date.now() - endedAt < 250) return
    lockCheck.pending = ""
    lockCheck.running = true
  }
  Process {
    id: lockCheck
    property string pending: ""   // a result that beat the answer
    command: ["omarchy-shell", "lock", "isLocked"]
    stdout: StdioCollector {
      onStreamFinished: if (text.trim() !== "true") {
        faceAddon.show()
        if (lockCheck.pending) faceAddon.finished(lockCheck.pending)
      }
    }
  }
  function show() {
    hold.stop()
    phase = "scan"
    guard.restart()
  }
  function finished(outcome) {
    if (lockCheck.running) { lockCheck.pending = outcome; return }
    if (phase !== "scan") return
    guard.stop()
    endedAt = Date.now()
    phase = outcome === "unlocked" ? "ok" : "fail"
    hold.interval = phase === "ok" ? 1100 : 850
    hold.restart()
  }
  Timer { id: hold; onTriggered: faceAddon.phase = "idle" }
  Timer { id: guard; interval: 25000; onTriggered: faceAddon.phase = "idle" }

  readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/glance"

  Process {
    id: frames
    running: true
    command: ["inotifywait", "-m", "-q", "-e", "moved_to", "--format", "%f", faceAddon.runtimeDir]
    stdout: SplitParser { onRead: function(line) { if (line === "preview.jpg") faceAddon.started() } }
    // The directory goes when glanced restarts (or isn't there yet).
    onRunningChanged: if (!running) framesRetry.restart()
  }
  Timer { id: framesRetry; interval: 3000; onTriggered: frames.running = true }

  Process {
    id: results
    running: true
    command: ["journalctl", "--user", "-u", "glanced", "-f", "-n", "0", "-o", "cat"]
    stdout: SplitParser {
      onRead: function(line) {
        var m = /\bscan: ([a-z_]+)/.exec(line)
        if (m) faceAddon.finished(m[1])
      }
    }
    onRunningChanged: if (!running) resultsRetry.restart()
  }
  Timer { id: resultsRetry; interval: 3000; onTriggered: results.running = true }

  // `omarchy-shell caelestia.face demo ok|fail`: the animation without a scan.
  IpcHandler {
    target: "caelestia.face"
    function demo(result: string): string {
      faceAddon.endedAt = 0
      faceAddon.show()
      demoEnd.outcome = result === "fail" ? "no_match" : "unlocked"
      demoEnd.restart()
      return "ok"
    }
  }
  Timer { id: demoEnd; property string outcome: "unlocked"; interval: 2200; onTriggered: faceAddon.finished(outcome) }
}
