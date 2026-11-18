-- SUPER + ALT + SPACE opens the vicinae fork (vicinae-fork) in place of the island
-- app launcher. Loaded after island-bindings.lua, which would otherwise rebind it.
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + ALT + SPACE", "Vicinae (fork)", "vicinae-fork toggle")
