import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../components"

// Claude and Codex usage in the control center, above the Sound slider.
// Installed into Island's views/control-center by caelestia-mode island and
// reading the usage records Omarchy's agent collectors keep.
// Shows what is left, not what is used.
CcSection {
  id: card
  anchors.fill: parent
  title: ""
  detail: card.stale ? "cached" : ""

  // The records Omarchy's own collectors keep (the same ones Island's Agents
  // pane shows), read straight from disk so the card fills in instantly; a
  // background refresh keeps them current.
  property var claudeRecord: null
  property var codexRecord: null
  readonly property string usageDir: card.center.host.home + "/.local/state/omarchy/agents/usage"
  readonly property bool stale: !!(claudeRecord && claudeRecord.limitsStale) || !!(codexRecord && codexRecord.limitsStale)

  FileView {
    path: card.usageDir + "/claude.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { card.claudeRecord = JSON.parse(text()) } catch (e) {} }
    onFileChanged: reload()
  }
  FileView {
    path: card.usageDir + "/codex.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { card.codexRecord = JSON.parse(text()) } catch (e) {} }
    onFileChanged: reload()
  }

  // { percent (used, 0-100) } for the first limit whose label matches.
  function bucket(record, pattern) {
    var limits = record && record.limits ? record.limits : []
    for (var i = 0; i < limits.length; i++)
      if (pattern.test(String(limits[i].label || ""))) return { percent: Number(limits[i].percent) * 100 }
    return null
  }

  function localPath(file) { return decodeURIComponent(String(Qt.resolvedUrl(file)).replace("file://", "")) }
  Process { id: updater }
  function refresh() {
    if (updater.running) return
    // Codex's collector can give up on its limits; codex-limits.py fills them in.
    updater.command = ["bash", "-c", 'omarchy-agent-usage-update claude codex; python3 "$1"', "bash",
      card.localPath("../../addons/agents/codex-limits.py")]
    updater.running = true
  }
  Component.onCompleted: refresh()
  Timer { interval: 5 * 60 * 1000; running: card.center.active; repeat: true; onTriggered: card.refresh() }
  Connections {
    target: card.center
    function onActiveChanged() { if (card.center.active) card.refresh() }
  }

  component Meter: Item {
    id: meter
    property string label: ""
    property var bucket: null
    property color tint: card.center.accent
    readonly property bool ok: !!bucket
    readonly property int remaining: ok ? Math.max(0, Math.min(100, Math.round(100 - bucket.percent))) : 0
    Layout.fillWidth: true
    Layout.preferredHeight: 28
    Text {
      anchors.left: parent.left
      anchors.top: parent.top
      text: meter.label
      color: card.center.textMuted
      font.family: card.center.host.theme.textFontFamily
      font.pixelSize: card.center.host.theme.size.subheadline
    }
    Text {
      anchors.right: parent.right
      anchors.top: parent.top
      text: meter.ok ? meter.remaining + "%" : "–"
      color: meter.ok && meter.remaining <= 10 ? card.center.host.theme.system.red : card.center.text
      font.family: card.center.host.theme.textFontFamily
      font.features: { "tnum": 1 }
      font.pixelSize: card.center.host.theme.size.subheadline
      font.weight: Font.DemiBold
    }
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: 5
      radius: 2.5
      color: card.center.well
      Rectangle {
        width: parent.width * meter.remaining / 100
        height: parent.height
        radius: parent.radius
        color: meter.remaining <= 10 ? card.center.host.theme.system.red : meter.tint
        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
      }
    }
  }

  component ProviderRow: RowLayout {
    id: prow
    property string name: ""
    property var provider: null
    property color tint: card.center.accent
    Layout.fillWidth: true
    spacing: 14
    Text {
      Layout.preferredWidth: 52
      text: prow.name
      color: card.center.text
      font.family: card.center.host.theme.textFontFamily
      font.pixelSize: card.center.host.theme.size.body
      font.weight: Font.DemiBold
    }
    Meter { label: "5 Hour"; tint: prow.tint; bucket: card.bucket(prow.provider, /5|session/i) }
    Meter { label: "Weekly"; tint: prow.tint; bucket: card.bucket(prow.provider, /^weekly/i) }
  }

  ProviderRow { Layout.topMargin: -24; name: "Claude"; provider: card.claudeRecord; tint: "#d97757" }
  ProviderRow { name: "Codex"; provider: card.codexRecord; tint: card.center.accent }
}
