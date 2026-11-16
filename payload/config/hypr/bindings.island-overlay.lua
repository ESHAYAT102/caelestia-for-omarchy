-- Island-only overrides. Appended to the Omarchy bindings by caelestia-mode island.
for _, keys in ipairs({ "SUPER + comma", "SUPER + period" }) do
  hl.unbind(keys)
  o.bind(keys, "Clear Island notifications",
    "omarchy-shell guilhermerisu.island clearNotifications")
end
