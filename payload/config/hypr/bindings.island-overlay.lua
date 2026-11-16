-- Island-only overrides. Appended to the Omarchy bindings by caelestia-mode island.
hl.unbind("SUPER + period")
o.bind("SUPER + period", "Clear Island notifications",
  "bash -c 'omarchy-shell notifications dismissAll; omarchy-shell island-notifications clearHistory'")
