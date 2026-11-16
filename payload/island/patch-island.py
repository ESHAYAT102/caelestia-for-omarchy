#!/usr/bin/env python3
"""Island plugin patches for caelestia-mode island (idempotent).

usage: patch-island.py <island plugin dir> <dir holding ReminderView.qml>

- Installs a native reminder view (views/reminder) and registers it.
- Points the control center's Set Reminder at it.
- Makes Omarchy-menu actions that would open a separate Omarchy overlay
  (reminders, clipboard, themes, wallpapers, keybindings) open the island's
  own view instead.
"""
import os
import re
import shutil
import sys

plugin, src = sys.argv[1], sys.argv[2]


def read(path):
  with open(path) as f:
    return f.read()


def write(path, text):
  with open(path, "w") as f:
    f.write(text)


# --- native reminder view -------------------------------------------------
view_src = os.path.join(src, "ReminderView.qml")
views_qml = os.path.join(plugin, "views/Views.qml")
if os.path.isfile(view_src) and os.path.isfile(views_qml):
  os.makedirs(os.path.join(plugin, "views/reminder"), exist_ok=True)
  shutil.copyfile(view_src, os.path.join(plugin, "views/reminder/ReminderView.qml"))
  s = read(views_qml)
  if "reminderSurface" not in s:
    s = s.replace('import "emoji"\n', 'import "emoji"\nimport "reminder"\n', 1)
    s = s.replace("emojiSurface, keybindsSurface", "emojiSurface, reminderSurface, keybindsSurface", 1)
    marker = "  Surface {\n    id: keybindsSurface"
    block = (
      "  Surface {\n    id: reminderSurface\n    host: views.host\n    viewName: \"reminder\"\n    fixedWidth: 600\n"
      "    ReminderView { host: views.host; active: reminderSurface.active; anchors.fill: parent }\n  }\n\n"
    )
    if marker in s:
      s = s.replace(marker, block + marker, 1)
      write(views_qml, s)

# --- native plugin picker (enable / disable / clone / remove) -------------
picker_src = os.path.join(src, "PluginPicker.qml")
if os.path.isfile(picker_src) and os.path.isfile(views_qml):
  os.makedirs(os.path.join(plugin, "views/plugins"), exist_ok=True)
  shutil.copyfile(picker_src, os.path.join(plugin, "views/plugins/PluginPicker.qml"))
  s = read(views_qml)
  if "pluginEnableSurface" not in s:
    s = s.replace('import "reminder"\n', 'import "reminder"\nimport "plugins"\n', 1)
    names = ["pluginEnableSurface", "pluginDisableSurface", "pluginCloneSurface", "pluginRemoveSurface"]
    s = s.replace("reminderSurface, keybindsSurface", "reminderSurface, " + ", ".join(names) + ", keybindsSurface", 1)
    marker = "  Surface {\n    id: keybindsSurface"
    blocks = ""
    for mode in ["enable", "disable", "clone", "remove"]:
      sid = "plugin" + mode.capitalize() + "Surface"
      blocks += ("  Surface {\n    id: %s\n    host: views.host\n    viewName: \"plugin-%s\"\n    fixedWidth: 600\n"
                 "    PluginPicker { host: views.host; mode: \"%s\"; active: %s.active; anchors.fill: parent }\n  }\n\n") % (sid, mode, mode, sid)
    if marker in s:
      write(views_qml, s.replace(marker, blocks + marker, 1))

# --- control center: Set Reminder opens the island view -------------------
controls = os.path.join(plugin, "views/control-center/Controls.qml")
if os.path.isfile(controls):
  s = read(controls)
  old = '    host.view = "rest"\n    Quickshell.execDetached(["omarchy-reminder", "-i"])'
  if old in s:
    write(controls, s.replace(old, '    host.view = "reminder"', 1))

# --- Omarchy menu: overlay-launching entries open island views ------------
menu = os.path.join(plugin, "views/menu/OmarchyMenu.qml")
if os.path.isfile(menu):
  s = read(menu)
  if "nativeView(" not in s:
    fn = r'''  // Menu actions that would open a separate Omarchy overlay open the
  // island's own view instead.
  function nativeView(command) {
    var c = String(command || "")
    if (/^omarchy-reminder\s+(-i|--interactive)\s*$/.test(c) || c.indexOf("summon omarchy.reminders") !== -1) return "reminder"
    if (c.indexOf("summon omarchy.clipboard") !== -1) return "clipboard"
    if (c.indexOf("summon omarchy.image-picker") !== -1 && c.indexOf("themes") !== -1) return "themes"
    if (c.indexOf("summon omarchy.image-picker") !== -1 && c.indexOf("background") !== -1) return "wallpapers"
    if (/^omarchy-menu-keybindings\s*$/.test(c)) return "keybinds"
    var pm = /^omarchy-menu-plugin\s+(enable|disable|clone|remove)\s*$/.exec(c)
    if (pm) return "plugin-" + pm[1]
    return ""
  }
'''
    s = s.replace("  function activate(row) {", fn + "  function activate(row) {", 1)
    s = s.replace(
      "    else if (row.action) run(row.action)",
      "    else if (row.action) { var nv = nativeView(row.action); if (nv) host.view = nv; else run(row.action) }", 1)
    write(menu, s)
  elif "plugin-" not in s:
    s = s.replace('    if (/^omarchy-menu-keybindings\\s*$/.test(c)) return "keybinds"\n',
      '    if (/^omarchy-menu-keybindings\\s*$/.test(c)) return "keybinds"\n'
      '    var pm = /^omarchy-menu-plugin\\s+(enable|disable|clone|remove)\\s*$/.exec(c)\n'
      '    if (pm) return "plugin-" + pm[1]\n', 1)
    write(menu, s)

# --- IPC: toggle both "Hide automatically" options -------------------------
island_qml = os.path.join(plugin, "Island.qml")
if os.path.isfile(island_qml):
  s = read(island_qml)
  if "function toggleAutoHide" not in s:
    fn = (
      "    // Flips both \"Hide automatically\" settings together (fullscreen and tiled).\n"
      "    function toggleAutoHide(): string {\n"
      "      var on = !(root.settings.autoHideFullscreen && root.settings.autoHideTiling)\n"
      "      root.settings.autoHideFullscreen = on\n"
      "      root.settings.autoHideTiling = on\n"
      "      return on ? \"hidden\" : \"shown\"\n"
      "    }\n"
    )
    marker = "    function showHistory(): string {"
    if marker in s:
      write(island_qml, s.replace(marker, fn + marker, 1))
