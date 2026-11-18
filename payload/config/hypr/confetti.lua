-- SUPER + ALT + SPACE fires confetti in place of the island app launcher.
-- Loaded after island-bindings.lua, which would otherwise rebind it.
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + ALT + SPACE", "Confetti", "omarchy-shell esh.confetti fire")
