import QtQuick
import ".."

// Tailscale devices as an island view (see TailscaleView): `show tailscale`.
Addon {
  id: tsAddon
  views: [{ name: "tailscale", width: 480, component: tsView }]
  Component {
    id: tsView
    TailscaleView { host: tsAddon.host; active: tsAddon.host.view === "tailscale" }
  }
}
