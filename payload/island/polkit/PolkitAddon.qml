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
  property var ask: ({ active: false })
  property string before: "rest"

  Component {
    id: polkitView
    PolkitView { host: polkitAddon.host; polkit: polkitAddon; active: polkitAddon.host.view === "polkit" }
  }

  FileView {
    id: stateFile
    path: polkitAddon.bridgeDir + "/state.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { return }
      if (parsed) polkitAddon.ask = parsed
    }
  }
  FileView { id: replyFile; path: polkitAddon.bridgeDir + "/reply.json" }

  function reply(action, password) {
    var out = { seq: ask.seq, action: action }
    if (password !== undefined) out.password = password
    replyFile.setText(JSON.stringify(out) + "\n")
  }

  onAskChanged: {
    if (ask.active) {
      reply("ack")
      if (host.view !== "polkit") { before = host.view; host.view = "polkit" }
    } else if (host.view === "polkit") {
      host.view = "rest"
    }
  }
}
