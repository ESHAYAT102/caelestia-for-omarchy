import QtQuick
import Quickshell.Io
import ".."
import "../../components/IconSource.js" as IconSource

// ZapFast (the native WhatsApp client) calls on the island: a ringing call
// asks for attention with the caller, a pulsing phone and Open / Dismiss,
// and a call in progress holds the pill with its length.
//
// ZapFast has no API, so calls are read off its own log
// (~/.local/state/zapfast/zapfast.log, "[CALL] incoming offer ...", and the
// lines that end them). It has no way to answer from outside either: Open
// brings its window forward, where the call is answered.
// Installed into Island's addons/zapfast by caelestia-mode island.
Addon {
  id: zapAddon
  pill: Component { ZapFastPill { zap: zapAddon } }
  ongoing: phase !== "idle"
  pillAsks: phase === "ringing"
  readonly property bool revealIsland: phase === "ringing"
  pillWidth: 380
  pillHeight: phase === "ringing" ? 76 : restHeight
  function pillClicked() { zapAddon.open() }

  readonly property string logPath: addon.option("log") || (host.home + "/.local/state/zapfast/zapfast.log")

  // idle | ringing | active
  property string phase: "idle"
  property string callId: ""
  property bool video: false
  property string caller: ""
  property string callerImage: ""
  property double startedAt: 0
  property double now: Date.now()
  readonly property double elapsed: startedAt > 0 ? Math.max(0, now - startedAt) : 0
  property string dismissedId: ""

  Timer {
    interval: 1000
    repeat: true
    running: zapAddon.phase !== "idle"
    onTriggered: zapAddon.now = Date.now()
  }
  // A ringing call with no end seen (the log can miss one): give up.
  Timer {
    id: ringLimit
    interval: 75000
    onTriggered: if (zapAddon.phase === "ringing") zapAddon.finish()
  }

  function timeText(ms) {
    var s = Math.floor(ms / 1000), m = Math.floor(s / 60)
    s = s % 60
    return m + ":" + (s < 10 ? "0" + s : s)
  }

  // The caller's name, when ZapFast also sent a notification for the call.
  function guessCaller() {
    var rows = host.notifications ? host.notifications.active || [] : []
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (/zapfast|whatsapp/i.test(String(r.app || "") + " " + String(r.appIcon || "")) && Date.now() - Number(r.timestamp || 0) < 15000)
        return { name: String(r.summary || ""), image: r.image ? IconSource.source(r.image) : "" }
    }
    return { name: "", image: "" }
  }

  function ring(id, isVideo) {
    callId = id
    video = isVideo
    var who = guessCaller()
    caller = who.name
    callerImage = who.image
    startedAt = Date.now()
    now = startedAt
    phase = "ringing"
    ringLimit.restart()
  }
  function answered() {
    if (phase === "idle") return
    phase = "active"
    startedAt = Date.now()
    now = startedAt
    ringLimit.stop()
  }
  function finish() {
    phase = "idle"
    callId = ""
    ringLimit.stop()
  }

  function handle(line) {
    var m = /\[CALL\] incoming offer call_id=(\S+) video=(\w+) group=(\w+)/.exec(line)
    if (m) { if (m[3] !== "true") ring(m[1], m[2] === "true"); return }
    if (phase === "idle") return
    if (/\[CALL\] (accepted|accepted locally|active) call_id=/.test(line)) { answered(); return }
    if (/\[CALL\] (resolved elsewhere|peer terminated|ended|ending|failed|rejecting|remote rejected|cleanup complete|media closed) /.test(line)
        || /\[CALL\] declining ringing/.test(line)) finish()
  }

  Process {
    id: follower
    running: true
    command: ["tail", "-F", "-n", "0", zapAddon.logPath]
    stdout: SplitParser { onRead: function(line) { zapAddon.handle(line) } }
  }
  // The setting can arrive after the addon starts: follow the right file.
  onLogPathChanged: { follower.running = false; restartFollow.restart() }
  Timer { id: restartFollow; interval: 300; onTriggered: follower.running = true }

  // Brings ZapFast forward (its window, or the tray copy's window).
  Process { id: opener }
  function open() {
    opener.command = ["bash", "-c",
      'a=$(hyprctl clients -j | jq -r \'[.[]|select(.class|test("zapfast";"i"))][0].address // empty\');' +
      'if [ -n "$a" ]; then hyprctl dispatch "hl.dsp.focus({ window = \\"address:$a\\" })" >/dev/null; else zapfast >/dev/null 2>&1 & fi']
    opener.running = true
  }
  function dismiss() {
    dismissedId = callId
    if (phase === "ringing") phase = "idle"
  }
}
