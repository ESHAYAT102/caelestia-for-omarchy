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
  // Ringing needs room for the caller and buttons; in a call only the phone
  // and the length sit beside the clock (wider once it shows hours).
  pillWidth: phase === "ringing" ? 380 : elapsed >= 3600000 ? 196 : 172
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

  // The caller's name, when ZapFast also sent a notification for the call: its title may be the name
  // or a generic "Incoming call" with the name in the body ("Name is calling you").
  function guessCaller() {
    var rows = host.notifications ? host.notifications.active || [] : []
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (!/zapfast|whatsapp/i.test(String(r.app || "") + " " + String(r.appIcon || "")) || Date.now() - Number(r.timestamp || 0) > 20000) continue
      var summary = String(r.summary || "").trim(), body = String(r.body || "").trim()
      var name = summary
      if (!summary || /^(incoming|whatsapp|zapfast|voice call|video call|missed)/i.test(summary) || /call/i.test(summary)) {
        var m = /^(.+?)\s+is calling/i.exec(body)
        name = m ? m[1] : (body.split("\n")[0] || "")
        if (/^(incoming|whatsapp|zapfast|voice call|video call)/i.test(name)) name = ""
      }
      if (name) return { name: name, image: r.image ? IconSource.source(r.image) : "" }
    }
    return { name: "", image: "" }
  }
  // The notification can land a moment after the call's log line: look again for a few seconds.
  property int lookTries: 0
  Timer {
    id: lookAgain
    interval: 400
    repeat: true
    onTriggered: {
      if (zapAddon.phase === "idle" || zapAddon.caller || ++zapAddon.lookTries > 15) {
        stop()
        if (!zapAddon.caller && zapAddon.phase !== "idle") zapAddon.noteMiss()
        return
      }
      var who = zapAddon.guessCaller()
      if (who.name) { zapAddon.caller = who.name; zapAddon.callerImage = who.image; stop() }
    }
  }
  // Nothing named the caller: leave what ZapFast's notifications looked like, to see why.
  Process { id: debugLog }
  function noteMiss() {
    var rows = host.notifications ? host.notifications.active || [] : []
    var seen = rows.map(function(r) { return String(r.app || "") + "|" + String(r.appIcon || "") + "|" + String(r.summary || "").slice(0, 40) + "|" + String(r.body || "").slice(0, 60) }).join(" ;; ")
    debugLog.command = ["bash", "-c", 'echo "$(date -Is) no caller; active notifications: $1" >> "$HOME/.local/state/zapfast-island.log"', "_", seen]
    debugLog.running = true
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
    lookTries = 0
    if (!caller) lookAgain.restart()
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
