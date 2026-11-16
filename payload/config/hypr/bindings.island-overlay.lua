-- Island-only overrides. Appended to the Omarchy bindings by caelestia-mode island.
hl.unbind("SUPER + period")
o.bind("SUPER + period", "Clear Island notifications",
  "omarchy-shell guilhermerisu.island clearNotifications")
