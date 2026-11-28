-- Island-only overrides. Appended to the Omarchy bindings by caelestia-mode island.
for _, keys in ipairs({ "SUPER + comma", "SUPER + period" }) do
  hl.unbind(keys)
  o.bind(keys, "Clear Island notifications",
    "omarchy-shell guilhermerisu.island clearNotifications")
end

hl.unbind("SUPER + CTRL + comma")
o.bind("SUPER + CTRL + comma", "Toggle Island focus",
  "omarchy-shell guilhermerisu.island toggleFocus")

hl.unbind("SUPER + I")
o.bind("SUPER + I", "Island settings",
  "omarchy-shell guilhermerisu.island show settings")

-- Omarchy menus that open separate overlays use the island's own views.
hl.unbind("SUPER + CTRL + R")
o.bind("SUPER + CTRL + R", "Set reminder",
  "omarchy-shell guilhermerisu.island show reminder")
hl.unbind("SUPER + K")
o.bind("SUPER + K", "Keybindings",
  "omarchy-shell guilhermerisu.island show keybinds")

-- Mission Control key: show/hide the island (both "Hide automatically" options).
hl.unbind("XF86Display")
o.bind("XF86Display", "Show/hide Island",
  "omarchy-shell guilhermerisu.island toggleAutoHide")
hl.unbind("SUPER + CTRL + A")
o.bind("SUPER + CTRL + A", "Audio", "omarchy-shell guilhermerisu.island show audio")
-- Open the storage card in place of Omanote.
hl.unbind("SUPER + Z")
o.bind("SUPER + Z", "Storage", "omarchy-shell guilhermerisu.island show storage")

-- The airplane-mode key (runs the update) is grabbed by caelestia-rfkill-key,
-- since the kernel would toggle the radios before a binding saw it.

-- SUPER + U runs the Omarchy update in the floating update window.
o.bind("SUPER + U", "Update Omarchy", "omarchy-launch-floating-terminal-with-presentation omarchy-update")

-- SUPER + CTRL + T shows the Tailscale devices in the island.
hl.unbind("SUPER + CTRL + T")
o.bind("SUPER + CTRL + T", "Tailscale devices", "omarchy-shell guilhermerisu.island show tailscale")

-- SUPER + L also tells the lock screen directly, so it starts the instant the
-- key goes down; the Omarchy lock command on the same key still runs.
o.bind("SUPER + L", nil, hl.dsp.global("caelestia:lock"))
