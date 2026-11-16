import QtQuick
import Quickshell.Services.Pipewire
import ".."

// SUPER + CTRL + A: the sound output in the island, with a volume slider that
// goes from 0 to 150% (PipeWire allows past 100), a mute button and the
// outputs to switch between. Opened with `omarchy-shell guilhermerisu.island
// show audio`. Installed into Island's addons/audio by caelestia-mode island.
Addon {
  id: audioAddon
  views: [{ name: "audio", width: 440, padding: 18, component: audioView }]

  Component {
    id: audioView
    AudioView { host: audioAddon.host; active: audioAddon.host.view === "audio" }
  }
}
