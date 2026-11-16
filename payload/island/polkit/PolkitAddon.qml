import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// The password prompt for privileged actions (pkexec, polkit), as the island:
// the notch morphs into the field. Omarchy's polkit agent (the esh.polkit copy
// caelestia-mode installs) publishes what to ask in state.json under
// $XDG_RUNTIME_DIR/omarchy-polkit and reads the answer from reply.json; both
// stay in that user-only directory. When this isn't running, the agent shows
// its own notch-style window instead.
Addon {
  id: polkitAddon
  views: [{ name: "polkit", width: 420, padding: 18, component: polkitView }]

  readonly property string bridgeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-polkit"
  // What's being asked, by whom: polkit (the agent's state.json) or sudo (its
  // askpass helper's askpass-state.json); the newer active one is shown.
  property var polkitAsk: ({ active: false })
  property var sudoAsk: ({ active: false })
  property string source: "polkit"
  readonly property var ask: source === "sudo" ? sudoAsk : polkitAsk
  property bool filesReady: false

  Component {
    id: polkitView
    PolkitView { host: polkitAddon.host; polkit: polkitAddon; active: polkitAddon.host.view === "polkit" }
  }

  // The files exist before they're watched (a watch doesn't see one created).
  Process {
    running: true
    command: ["bash", "-c", 'umask 077; mkdir -p "$1"; touch "$1/state.json" "$1/askpass-state.json"', "bash", polkitAddon.bridgeDir]
    onExited: polkitAddon.filesReady = true
  }

  FileView {
    path: polkitAddon.filesReady ? polkitAddon.bridgeDir + "/state.json" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { return }
      if (parsed) { if (parsed.active) polkitAddon.source = "polkit"; polkitAddon.polkitAsk = parsed }
    }
  }
  FileView {
    path: polkitAddon.filesReady ? polkitAddon.bridgeDir + "/askpass-state.json" : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { return }
      if (parsed) { if (parsed.active) polkitAddon.source = "sudo"; polkitAddon.sudoAsk = parsed }
    }
  }
  FileView { id: polkitReply; path: polkitAddon.bridgeDir + "/reply.json" }
  FileView { id: sudoReply; path: polkitAddon.bridgeDir + "/askpass-reply.json" }

  function reply(action, password) {
    var out = { seq: ask.seq, action: action }
    if (password !== undefined) out.password = password
    ;(source === "sudo" ? sudoReply : polkitReply).setText(JSON.stringify(out) + "\n")
  }

  // Shows the prompt while either is active, hides it when none is.
  readonly property bool anyActive: !!(polkitAsk.active || sudoAsk.active)
  onAnyActiveChanged: if (!anyActive && host.view === "polkit") host.view = "rest"
  onAskChanged: {
    if (ask.active) {
      reply("ack")
      if (host.view !== "polkit") host.view = "polkit"
    }
  }
}
