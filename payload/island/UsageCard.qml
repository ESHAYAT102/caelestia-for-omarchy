import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../components"

// Claude and Codex usage in the control center, above the Sound slider.
// Installed into Island's views/control-center by caelestia-mode island and
// fed by the caelestia-usage helper (the CLIs' own /usage and rate limits).
// Shows what is left, not what is used.
CcSection {
  id: card
  anchors.fill: parent
  title: ""
  detail: card.stale ? "cached" : ""

  property var info: ({})
  readonly property bool stale: !!(info.claude && info.claude.stale) || !!(info.codex && info.codex.stale)

  Process {
    id: fetcher
    command: ["caelestia-usage"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { card.info = JSON.parse(text) } catch (e) {}
      }
    }
  }
  function refresh() { if (!fetcher.running) fetcher.running = true }
  Component.onCompleted: refresh()
  Timer { interval: 60000; running: card.center.active; repeat: true; onTriggered: card.refresh() }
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
    Meter { label: "5 Hour"; tint: prow.tint; bucket: prow.provider && prow.provider.ok ? prow.provider.session : null }
    Meter { label: "Weekly"; tint: prow.tint; bucket: prow.provider && prow.provider.ok ? prow.provider.weekly : null }
  }

  ProviderRow { Layout.topMargin: -24; name: "Claude"; provider: card.info.claude || null; tint: "#d97757" }
  ProviderRow { name: "Codex"; provider: card.info.codex || null; tint: card.center.accent }
}
