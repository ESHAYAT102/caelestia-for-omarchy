import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"

// Pick a shell plugin to enable, disable, clone or remove, inside the island
// (replaces Omarchy's separate "Enable plugin…" overlay from
// omarchy-menu-plugin). `mode` is enable | disable | clone | remove; the
// lists and the commands are the same ones omarchy-menu-plugin uses.
// Installed by caelestia-mode island.
ListPicker {
  id: picker
  property string mode: "enable"
  placeholder: mode === "enable" ? "Enable plugin…" : mode === "disable" ? "Disable plugin…"
    : mode === "clone" ? "Clone plugin…" : "Remove plugin…"
  emptyText: loaded ? "No plugins to " + mode : "Loading plugins…"
  rowHeight: 54
  visibleRows: 7

  property var plugins: []
  property bool loaded: false

  function eligible(p) {
    if (mode === "enable") return !p.enabled
    if (mode === "disable") return p.canDisable && p.enabled
    if (mode === "clone") return p.firstParty && !plugins.some(function(o) { return o.clonedFrom === p.id })
    return !p.firstParty
  }
  items: {
    var q = query.trim().toLowerCase()
    return plugins.filter(function(p) {
      return eligible(p) && (!q || (p.name + " " + p.id).toLowerCase().indexOf(q) !== -1)
    })
  }

  onActiveChanged: if (active) { loaded = false; loader.running = true }
  Process {
    id: loader
    command: ["omarchy-plugin-list", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { picker.plugins = JSON.parse(text) } catch (e) { picker.plugins = [] }
        picker.loaded = true
      }
    }
  }

  onChosen: function(entry) { act(entry) }
  Process { id: runner }
  function act(p) {
    if (!p) return
    host.view = "rest"
    var q = "'" + String(p.id).replace(/'/g, "'\\''") + "'"
    if (mode === "clone")
      runner.command = ["bash", "-lc", "omarchy-launch-floating-terminal-with-presentation \"omarchy-plugin-clone " + q + " --edit\""]
    else if (mode === "remove")
      runner.command = ["bash", "-lc", "omarchy-launch-floating-terminal-with-presentation \"omarchy-plugin-remove " + q + "\""]
    else
      runner.command = ["bash", "-lc", "omarchy-plugin-" + mode + " " + q]
    runner.startDetached()
  }

  row: Component {
    Item {
      id: line
      property var entry: ({})
      property bool selected: false
      Text {
        id: glyph
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: "󰐱"
        color: picker.host.theme.muted
        font.family: picker.host.theme.fontFamily
        font.pixelSize: picker.host.theme.px(18)
      }
      Column {
        anchors.left: glyph.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        Text {
          width: parent.width
          text: String(line.entry.name || "")
          elide: Text.ElideRight
          color: picker.host.theme.text
          font.family: picker.host.theme.textFontFamily
          font.pixelSize: picker.host.theme.size.title3
          font.weight: Font.Medium
        }
        Text {
          width: parent.width
          text: String(line.entry.id || "")
          elide: Text.ElideMiddle
          color: picker.host.theme.muted
          font.family: picker.host.theme.textFontFamily
          font.pixelSize: picker.host.theme.size.subheadline
        }
      }
    }
  }
}
