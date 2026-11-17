import QtQuick
import Quickshell
import Quickshell.Io
import "../../components"

// Your tailnet: every device with its name, IP, system and whether it is
// online. Enter or a click copies the device's IP, → copies its MagicDNS
// name. Type to filter by name, IP or system. Refreshes while open.
ListPicker {
  id: ts
  placeholder: "Search devices"
  emptyText: statusError !== "" ? statusError : (loaded ? "No devices match" : "Asking Tailscale…")
  rowHeight: 52
  visibleRows: 7
  items: rows
  onChosen: function(entry) { copy(entry, false) }
  onKeyFilter: function(event) {
    if (event.key === Qt.Key_Right && query === "" && selected) { copy(selected, true); event.accepted = true }
  }
  onActiveChanged: { if (active) refresh() }

  property var devices: []
  property bool loaded: false
  property string statusError: ""

  Timer { interval: 5000; repeat: true; running: ts.active; onTriggered: ts.refresh() }
  Process {
    id: statusProc
    command: ["tailscale", "status", "--json"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: ts.parse(text) }
    stderr: StdioCollector { id: statusErr; waitForEnd: true }
  }
  function refresh() { if (!statusProc.running) statusProc.running = true }

  function ago(iso) {
    var t = Date.parse(iso)
    if (!t || t < 86400000) return ""
    var s = Math.max(0, (Date.now() - t) / 1000)
    if (s < 90) return "just now"
    if (s < 5400) return Math.round(s / 60) + "m ago"
    if (s < 129600) return Math.round(s / 3600) + "h ago"
    return Math.round(s / 86400) + "d ago"
  }
  function parse(raw) {
    var data
    try { data = JSON.parse(raw) } catch (e) {
      statusError = String(statusErr.text || "").trim() || "Tailscale isn't running"
      devices = []; loaded = true; return
    }
    if (data.BackendState && data.BackendState !== "Running") {
      statusError = "Tailscale is " + String(data.BackendState).toLowerCase()
      devices = []; loaded = true; return
    }
    statusError = ""
    var list = []
    function add(p, self) {
      var ips = p.TailscaleIPs || []
      var v4 = ips.filter(function(a) { return a.indexOf(":") < 0 })[0] || ips[0] || ""
      var dns = String(p.DNSName || "").replace(/\.$/, "")
      list.push({ name: String(p.HostName || dns), dns: dns, ip: v4, ips: ips, os: String(p.OS || ""),
        online: !!p.Online || self, self: self, exit: !!p.ExitNode, seen: ago(p.LastSeen) })
    }
    if (data.Self) add(data.Self, true)
    var peers = data.Peer || {}
    Object.keys(peers).forEach(function(k) { add(peers[k], false) })
    list.sort(function(a, b) {
      if (a.self !== b.self) return a.self ? -1 : 1
      if (a.online !== b.online) return a.online ? -1 : 1
      return a.name.toLowerCase().localeCompare(b.name.toLowerCase())
    })
    devices = list
    loaded = true
  }

  readonly property var rows: {
    var q = query.trim().toLowerCase()
    return devices.filter(function(d) {
      return !q || (d.name + " " + d.dns + " " + d.ip + " " + d.os).toLowerCase().indexOf(q) >= 0
    }).map(function(d) {
      var detail = d.ip + "  ·  " + d.os + (d.self ? "  ·  this device" : d.online ? "" : (d.seen ? "  ·  seen " + d.seen : "  ·  offline"))
      if (d.exit) detail += "  ·  exit node"
      return { key: d.dns || d.name, label: d.name, detail: detail, online: d.online, ip: d.ip, dns: d.dns }
    })
  }

  Process { id: copier }
  function copy(row, name) {
    if (!row) return
    var value = name ? row.dns : row.ip
    if (!value) return
    copier.command = ["bash", "-c", "printf '%s' \"$1\" | wl-copy", "--", value]
    copier.startDetached()
    host.view = "rest"
    host.showFeedback("Copied " + value, 1800, "system")
  }

  row: Component {
    Item {
      id: tsRow
      property var entry: ({})
      property bool selected: false
      Rectangle {
        id: dot
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 10; height: 10; radius: 5
        color: tsRow.entry.online ? "#34c759" : ts.host.theme.muted
        opacity: tsRow.entry.online ? 1 : 0.5
      }
      Column {
        anchors.left: dot.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
          width: parent.width
          text: String(tsRow.entry.label || "")
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: tsRow.entry.online ? ts.host.theme.text : ts.host.theme.muted
          font.family: ts.host.theme.textFontFamily
          font.pixelSize: ts.host.theme.size.title3
          font.weight: Font.Medium
        }
        Text {
          width: parent.width
          text: String(tsRow.entry.detail || "")
          textFormat: Text.PlainText
          elide: Text.ElideRight
          color: ts.host.theme.muted
          font.family: ts.host.theme.textFontFamily
          font.pixelSize: ts.host.theme.size.subheadline
        }
      }
    }
  }
}
