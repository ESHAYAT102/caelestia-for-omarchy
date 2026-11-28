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

# --- synced lyrics under the now-playing controls --------------------------
lyrics_src = os.path.join(src, "LyricsSection.qml")
player_qml = os.path.join(plugin, "views/player/PlayerView.qml")
if os.path.isfile(lyrics_src) and os.path.isfile(player_qml):
  shutil.copyfile(lyrics_src, os.path.join(plugin, "views/player/LyricsSection.qml"))
  s = read(player_qml)
  if "LyricsSection" not in s:
    tail = "    }\n  }\n}"
    stripped = s.rstrip()
    if stripped.endswith(tail):
      block = ("    }\n\n    // ---------- Lyrics ----------\n\n"
               "    LyricsSection {\n      Layout.fillWidth: true\n      Layout.topMargin: 16\n      view: player\n    }\n  }\n}\n")
      write(player_qml, stripped[:-len(tail)] + block)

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

# --- notification pictures that survive closing and shell restarts -------
# A sender's picture (a browser's site icon, a chat avatar) is only on the live
# notification: its image handle or temp file is gone once the notification is
# closed (Omarchy's history keeps just the app icon) or the shell restarts,
# which leaves the bell. Save each picture to a cache file as soon as the
# notification arrives, and show that copy first.
client_qml = os.path.join(plugin, "services/NotificationClient.qml")
cache_expr = (
  'home + "/.cache/island-notification-icons/"'
  ' + String((row.app || "") + "-" + (row.timestamp || "")).replace(/[^A-Za-z0-9._-]/g, "_") + ".png"')
if os.path.isfile(client_qml):
  s = read(client_qml)
  if "iconCache" not in s:
    s = s.replace("  onHistoryVisibleChanged:", (
      "  // Where a notification's picture is kept once it has been shown (the\n"
      "  // banner saves it, NotificationHistory reads it back).\n"
      "  function iconCachePath(row) {\n"
      "    return client.home + \"/.cache/island-notification-icons/\"\n"
      "      + String((row.app || \"\") + \"-\" + (row.timestamp || \"\")).replace(/[^A-Za-z0-9._-]/g, \"_\") + \".png\"\n"
      "  }\n"
      "  Process { running: true; command: [\"mkdir\", \"-p\", client.home + \"/.cache/island-notification-icons\"] }\n"
      "\n"
      "  onHistoryVisibleChanged:"), 1)
    write(client_qml, s)

history_qml = os.path.join(plugin, "views/control-center/NotificationHistory.qml")
if os.path.isfile(history_qml):
  s = read(history_qml)
  if "iconCachePath" not in s:
    old_props = (
      "          property bool imageFailed: false\n"
      "          readonly property string source: history.center.host.notifications.iconSource(note.modelData, imageFailed)\n")
    new_props = (
      "          // 0: the saved copy of the picture, 1: the picture as sent,\n"
      "          // 2: the app icon, 3: none.\n"
      "          property int stage: 0\n"
      "          readonly property string source: stage === 0 ? \"file://\" + history.center.host.notifications.iconCachePath(note.modelData)\n"
      "            : stage === 1 ? history.center.host.notifications.iconSource(note.modelData, false)\n"
      "            : stage === 2 ? history.center.host.notifications.iconSource(note.modelData, true) : \"\"\n")
    if old_props not in s:
      sys.exit("NotificationHistory.qml: avatar source not found")
    s = s.replace(old_props, new_props, 1)
    write(history_qml, s)
  s = read(history_qml)
  if "avatar.stage < 3" not in s:
    old_status = "            onStatusChanged: if (status === Image.Error) avatar.imageFailed = true\n"
    if old_status not in s:
      sys.exit("NotificationHistory.qml: avatar image handler not found")
    s = s.replace(old_status,
      "            onStatusChanged: if (status === Image.Error || (status === Image.Null && avatar.stage < 3)) avatar.stage = avatar.stage + 1\n", 1)
    s = s.replace("            sourceSize.width: 60\n            sourceSize.height: 60\n",
      "            sourceSize.width: 128\n            sourceSize.height: 128\n", 1)
    write(history_qml, s)

pill_qml = os.path.join(plugin, "components/NotificationPill.qml")
if os.path.isfile(pill_qml):
  s = read(pill_qml)
  old = "      onStatusChanged: if (status === Image.Error) pill.imageFailed = true\n"
  if "iconCachePath" not in s and old in s:
    s = s.replace(old,
      "      onStatusChanged: {\n"
      "        if (status === Image.Error) pill.imageFailed = true\n"
      "        else if (status === Image.Ready && pill.row.image)\n"
      "          Qt.callLater(function() { appTileImage.grabToImage(function(r) { r.saveToFile(pill.host.notifications.iconCachePath(pill.row)) }, Qt.size(128, 128)) })\n"
      "      }\n", 1)
    s = s.replace("      sourceSize.width: 100\n      sourceSize.height: 100\n", "      sourceSize.width: 128\n      sourceSize.height: 128\n", 1)
    write(pill_qml, s)

# --- notifications that never show ------------------------------------------
# Instagram DMs in the browser come with a second, generic "You have unseen
# notifications." banner next to the real one. Drop it from the feed and the
# history (so no banner, no pill, no entry in the control center).
if os.path.isfile(client_qml):
  s = read(client_qml)
  if "function blocked(" not in s:
    s = s.replace("  function loadFeed(raw) {",
      "  // Notifications that are never shown.\n"
      "  function blocked(row) {\n"
      "    return /^instagram$/i.test(String(row.summary || \"\").trim())\n"
      "      && /^you have unseen notifications\\.?$/i.test(String(row.body || \"\").trim())\n"
      "  }\n\n"
      "  function loadFeed(raw) {", 1)
    old = "var rows = Array.isArray(parsed.active) ? parsed.active : []"
    if old in s:
      s = s.replace(old, "var rows = (Array.isArray(parsed.active) ? parsed.active : []).filter(function(r) { return !client.blocked(r) })", 1)
    old = 'if (!e || typeof e !== "object" || !e.key) continue'
    if old in s:
      s = s.replace(old, old + "\n        if (client.blocked({ summary: e.summary, body: plain(e.body) })) continue", 1)
    write(client_qml, s)

# --- overall size of the island ---------------------------------------------
if os.path.isfile(island_qml):
  s = read(island_qml)
  new = re.sub(r"(readonly property real uiScale: )[0-9.]+", r"\g<1>0.7", s, count=1)
  if new != s:
    write(island_qml, new)

# --- ZapFast call widget ------------------------------------------------------
# An addon (addons/zapfast) that puts a ringing ZapFast call on the island.
zap_src = os.path.join(src, "zapfast")
addons_qml = os.path.join(plugin, "addons/Addons.qml")
if os.path.isdir(zap_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/zapfast")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(zap_src):
    shutil.copyfile(os.path.join(zap_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "zapfast"' not in s:
    entry = (
      '    { id: "zapfast", name: "ZapFast Calls", icon: "\U000f03f2", color: "#25d366", default: true, source: "zapfast/ZapFastAddon.qml",\n'
      '      description: "A ringing ZapFast (WhatsApp) call on the island",\n'
      '      options: [\n'
      '        { key: "log", label: "ZapFast log", detail: "Where calls are read from; empty for ZapFast\'s own", type: "text", default: "", placeholder: "~/.local/state/zapfast/zapfast.log" }\n'
      '      ] },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; ZapFast widget not registered", file=sys.stderr)

# --- polkit password prompt ---------------------------------------------------
# An addon (addons/polkit) with a view the notch morphs into for pkexec/polkit
# password prompts (the esh.polkit agent publishes them, see payload/polkit).
polkit_src = os.path.join(src, "polkit")
if os.path.isdir(polkit_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/polkit")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(polkit_src):
    shutil.copyfile(os.path.join(polkit_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "polkit"' not in s:
    entry = (
      '    { id: "polkit", name: "Password Prompt", icon: "\\U000f033e", color: "#5e5ce6", default: true, source: "polkit/PolkitAddon.qml",\n'
      '      description: "The password prompt for privileged actions, in the island" },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; polkit prompt not registered", file=sys.stderr)

# --- audio view (SUPER + CTRL + A) ---------------------------------------------
audio_src = os.path.join(src, "audio")
if os.path.isdir(audio_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/audio")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(audio_src):
    shutil.copyfile(os.path.join(audio_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "audio"' not in s:
    entry = (
      '    { id: "audio", name: "Audio", icon: "\\U000f057e", color: "#0a84ff", default: true, source: "audio/AudioAddon.qml",\n'
      '      description: "Output volume from 0 to 150%, mute and outputs (show audio)" },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; audio view not registered", file=sys.stderr)

# --- storage card (SUPER + Z) ----------------------------------------------
# An addon whose view the notch grows into: a dithered storage bar drawn by a GPU shader (storage/Dither),
# measured in the background; nothing is deleted.
storage_src = os.path.join(src, "storage")
if os.path.isdir(storage_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/storage")
  shutil.rmtree(dest, ignore_errors=True)
  shutil.copytree(storage_src, dest)
  s = read(addons_qml)
  if 'id: "storage"' not in s:
    entry = (
      '    { id: "storage", name: "Storage", icon: "\\U000f02ca", color: "#f97316", default: true, source: "storage/StorageAddon.qml",\n'
      '      description: "What takes up this disk, as a dithered bar with a cleanup suggestion (show storage)",\n'
      '      options: [\n'
      '        { key: "demo", label: "Reference data", detail: "Show the reference design\\\'s numbers instead of this machine\\\'s", type: "switch", default: false }\n'
      '      ] },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; storage card not registered", file=sys.stderr)

# --- voxtype dictation pill -----------------------------------------------------
voxtype_src = os.path.join(src, "voxtype")
if os.path.isdir(voxtype_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/voxtype")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(voxtype_src):
    shutil.copyfile(os.path.join(voxtype_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "voxtype"' not in s:
    entry = (
      '    { id: "voxtype", name: "Voxtype", icon: "\\U000f036c", color: "#ff453a", default: true, source: "voxtype/VoxtypeAddon.qml",\n'
      '      description: "Dictation (Voxtype) recording and transcribing on the island" },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; Voxtype not registered", file=sys.stderr)

# --- addon pills that must be seen --------------------------------------------------
# "Hide automatically" (fullscreen / tiled windows) keeps the resting island away,
# and an addon's pill is drawn on the resting island, so a ringing call or a
# dictation in progress would never show. An addon that sets `revealIsland`
# while it matters brings the island back (ZapFast ringing, Voxtype).
if os.path.isfile(island_qml):
  s = read(island_qml)
  old = '          && (root.view === "rest" || hasScreensaver)\n'
  new = old + '          && !(root.addons.ongoing && root.addons.ongoing.revealIsland === true)\n'
  if "revealIsland" not in s:
    if old in s:
      write(island_qml, s.replace(old, new, 1))
    else:
      print("patch-island: auto-hide condition not found; addon pills may stay hidden", file=sys.stderr)

# --- steady sound wave -------------------------------------------------------------
# SoundWave is a Row, so it was as tall as its tallest bar: laid out by its middle
# or top, it drifted up and down with the bars. A fixed height keeps it still.
wave_qml = os.path.join(plugin, "components/SoundWave.qml")
if os.path.isfile(wave_qml):
  s = read(wave_qml)
  old = "  spacing: barWidth\n"
  # (A Row's implicitHeight is read-only, so a layout is told the height with Layout.preferredHeight.)
  if "Layout.preferredHeight: maxHeight" not in s and old in s:
    s = s.replace("  implicitHeight: maxHeight\n", "").replace("  height: maxHeight\n", "")
    s = s.replace("import QtQuick\n", "import QtQuick\nimport QtQuick.Layouts\n", 1)
    write(wave_qml, s.replace(old, old + "  height: maxHeight\n  Layout.preferredHeight: maxHeight\n", 1))

# The expanded player's wave, centred on the track name's line (it sat a little high).
player_qml = os.path.join(plugin, "views/player/PlayerView.qml")
if os.path.isfile(player_qml):
  s = read(player_qml)
  old = "        Layout.topMargin: 10\n        color: player.host.nowPlaying.tint"
  if old in s:
    write(player_qml, s.replace(old, old.replace("topMargin: 10", "topMargin: 13.5"), 1))

# --- update button in the control center ---------------------------------------------
# Beside the pencil and the settings gear: the same as the Caelestia update
# popout's button, a floating terminal running caelestia-update-all.
cc_qml = os.path.join(plugin, "views/control-center/ControlCenter.qml")
if os.path.isfile(cc_qml):
  s = read(cc_qml)
  marker = '        onClicked: cc.host.view = "settings"\n      }\n    }\n'
  button = '''    Rectangle {
      id: updateButton
      scale: updateMouse.pressed ? 0.92 : 1
      Behavior on scale { MotionAnimation { theme: cc.host.theme; pace: updateMouse.pressed ? "press" : "standard" } }
      Layout.preferredWidth: 28
      Layout.preferredHeight: 28
      radius: 14
      color: updateTip.hovered ? cc.well : "transparent"
      Behavior on color { MotionColorAnimation { theme: cc.host.theme } }
      Tooltip { id: updateTip; theme: cc.host.theme; text: "Update system" }
      Text {
        anchors.centerIn: parent
        text: "\U000f06b0"
        color: cc.text
        font.family: cc.iconFont
        font.pixelSize: cc.host.theme.px(15)
      }
      MouseArea {
        id: updateMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "caelestia-update-all"])
          cc.host.view = "rest"
        }
      }
    }
'''
  if "id: updateButton" not in s and marker in s:
    s = s.replace(marker, marker + button, 1)
    if "\nimport Quickshell\n" not in s:
      s = s.replace("import QtQuick.Layouts\n", "import QtQuick.Layouts\nimport Quickshell\n", 1)
    write(cc_qml, s)
  elif "id: updateButton" not in s:
    print("patch-island: control center header not found; update button not added", file=sys.stderr)

# --- pending updates -----------------------------------------------------------------
# An addon (addons/updates) that checks for them, and a badge on the update button.
updates_src = os.path.join(src, "updates")
if os.path.isdir(updates_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/updates")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(updates_src):
    shutil.copyfile(os.path.join(updates_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "updates"' not in s:
    entry = (
      '    { id: "updates", name: "Updates", icon: "\\U000f06b0", color: "#ff9f0a", default: true, source: "updates/UpdatesAddon.qml",\n'
      '      description: "Tells you about pending system updates, with a badge on the Control Center\'s update button" },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; Updates not registered", file=sys.stderr)

if os.path.isfile(cc_qml):
  s = read(cc_qml)
  tip = '      Tooltip { id: updateTip; theme: cc.host.theme; text: "Update system" }\n'
  badge = (
    '      readonly property var updates: cc.host.addons.root("updates")\n'
    '      readonly property int pending: updates ? updates.count : 0\n'
    '      Tooltip { id: updateTip; theme: cc.host.theme; text: updateButton.pending > 0 ? updateButton.pending + (updateButton.pending === 1 ? " update available" : " updates available") : "Update system" }\n'
    '      // updatesBadge: the count of pending updates.\n'
    '      Rectangle {\n'
    '        visible: updateButton.pending > 0\n'
    '        anchors.top: parent.top\n'
    '        anchors.right: parent.right\n'
    '        anchors.topMargin: -2\n'
    '        anchors.rightMargin: -3\n'
    '        width: Math.max(14, badgeText.implicitWidth + 7)\n'
    '        height: 14\n'
    '        radius: 7\n'
    '        color: "#ff9f0a"\n'
    '        Text {\n'
    '          id: badgeText\n'
    '          anchors.centerIn: parent\n'
    '          text: updateButton.pending > 99 ? "99+" : String(updateButton.pending)\n'
    '          color: "#000000"\n'
    '          font.pixelSize: 9\n'
    '          font.weight: Font.Bold\n'
    '        }\n'
    '      }\n')
  if "updatesBadge" not in s and tip in s:
    s = s.replace(tip, badge, 1)
    s = s.replace('Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "caelestia-update-all"])\n',
                  'Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "caelestia-update-all"])\n          if (updateButton.updates) updateButton.updates.updateStarted()\n', 1)
    write(cc_qml, s)

# --- a wider resting island ----------------------------------------------------
if os.path.isfile(island_qml):
  s = read(island_qml)
  old_w = "            : 100 + clockExtra\n"
  new_w = "            : 100 + clockExtra + 45  // restWider\n"
  if old_w in s:
    write(island_qml, s.replace(old_w, new_w, 1))

# --- the workspace pill as wide as the resting island ---------------------------
ws_qml = os.path.join(plugin, "components/WorkspacePill.qml")
if os.path.isfile(island_qml) and os.path.isfile(ws_qml):
  s = read(island_qml)
  anchor = "  readonly property real clockHeight:"
  if "restingWidth" not in s and anchor in s:
    s = s.replace(anchor, "  // restingWidth: what the idle island measures (see restWider), for pills that match it.\n  property real restingWidth: 145\n" + anchor, 1)
  elif "readonly property real restingWidth: island.clockExtra + 145" in s:
    s = s.replace("  readonly property real restingWidth: island.clockExtra + 145\n", "  property real restingWidth: 145\n", 1)
  glance = "          GlanceBar {\n            id: glanceBar\n"
  if "restingWidthBinding" not in s and glance in s:
    s = s.replace(glance, "          Binding { id: restingWidthBinding; target: root; property: \"restingWidth\"; value: island.clockExtra + 145 }\n" + glance, 1)
  write(island_qml, s)
  w = read(ws_qml)
  old = "  pillWidth: host.workspaceIds.length * (slot + gap) + 42\n"
  if old in w:
    write(ws_qml, w.replace(old, "  pillWidth: Math.max(host.workspaceIds.length * (slot + gap) + 42, host.restingWidth)\n", 1))

# --- emoji picker: type straight into Zen / Firefox -----------------------------
emoji_qml = os.path.join(plugin, "views/emoji/EmojiPicker.qml")
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  old = "      'sleep 0.25; wtype -M shift -k Insert -m shift 2>/dev/null; sleep 0.2; kill \"$copy\" 2>/dev/null',\n"
  new = ("      'sleep 0.25; ' +\n"
         "      // zenTyping: Zen and Firefox ignore the Shift+Insert paste, so type the emoji into them.\n"
         "      'case \"$(hyprctl activewindow -j 2>/dev/null | jq -r .class)\" in zen*|firefox*|Zen*|Firefox*) wtype -- \"$1\" 2>/dev/null;; *) wtype -M shift -k Insert -m shift 2>/dev/null;; esac; ' +\n"
         "      'sleep 0.2; kill \"$copy\" 2>/dev/null',\n")
  if "zenTyping" not in s and old in s:
    write(emoji_qml, s.replace(old, new, 1))

# --- FileView.text() in signal handlers -----------------------------------------
# On this Quickshell a bare text() inside onLoaded can resolve to a property and
# throw "Property 'text' ... is not a function", which left the clipboard, emoji
# picker, Omarchy menu and launcher empty. Calling it on the FileView's id works.
def explicit_text(rel, needle, ident, call_old, call_new):
  path = os.path.join(plugin, rel)
  if not os.path.isfile(path):
    return
  s = read(path)
  if call_old not in s or call_new in s:
    return
  if needle and needle in s and ("id: " + ident) not in s:
    head, _, tail = needle.partition("FileView {\n")
    s = s.replace(needle, head + "FileView {\n    id: " + ident + "\n" + tail, 1)
  write(path, s.replace(call_old, call_new, 1))

explicit_text("views/clipboard/ClipboardList.qml", "", "historyFile",
  "clipboard.historyLoaded(text())", "clipboard.historyLoaded(historyFile.text())")
explicit_text("views/emoji/EmojiPicker.qml", "  FileView {\n", "emojiFile",
  "EmojiSearch.parseEmojis(text())", "EmojiSearch.parseEmojis(emojiFile.text())")
explicit_text("views/menu/OmarchyMenu.qml", '  FileView {\n    path: menu.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"\n', "menuDefaultFile",
  "menu.defaultItems = MenuModel.parseMenuJsonc(text())", "menu.defaultItems = MenuModel.parseMenuJsonc(menuDefaultFile.text())")
explicit_text("views/menu/OmarchyMenu.qml", '  FileView {\n    path: menu.host.home + "/.config/omarchy/extensions/omarchy-menu.jsonc"\n', "menuUserFile",
  "menu.userItems = MenuModel.parseMenuJsonc(text())", "menu.userItems = MenuModel.parseMenuJsonc(menuUserFile.text())")
explicit_text("views/launcher/AppLauncher.qml", '  FileView {\n    path: launcher.omarchyPath + "/default/omarchy/launcher.hides"\n', "launcherHidesFile",
  "launcher.configuredHidden = launcher.idSet(text())", "launcher.configuredHidden = launcher.idSet(launcherHidesFile.text())")
explicit_text("services/ClipboardWatcher.qml", '  FileView {\n    path: watcher.home + "/.local/state/omarchy/clipboard-history.json"\n', "watchHistoryFile",
  "watcher.historyChanged(text())", "watcher.historyChanged(watchHistoryFile.text())")

# --- emoji picker: blank emoji ---------------------------------------------------
# With a mipmapped layer some emoji (cat, wilted flower...) rendered blank.
# A plain smooth layer draws all of them and still looks clean.
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "layer.mipmap: true" in s:
    write(emoji_qml, s.replace("layer.mipmap: true", "layer.mipmap: false"))

# --- Omarchy menu: search the web when nothing matches ---------------------------
menu_qml = os.path.join(plugin, "views/menu/OmarchyMenu.qml")
if os.path.isfile(menu_qml):
  s = read(menu_qml)
  old = "    return results\n  }\n\n  function openMenu("
  new = ("    // webSearch: nothing matched, so offer the query as a DuckDuckGo search\n"
         "    if (q && !results.length) {\n"
         "      return [{ addonRow: true, key: \"web-search\", label: \"Search DuckDuckGo\", detail: q,\n"
         "        glyph: \"\\udb80\\udf49\", tile: \"#de5833\", ink: \"#ffffff\",\n"
         "        run: function() { menu.run(\"xdg-open \" + menu.shellQuote(\"https://duckduckgo.com/?q=\" + encodeURIComponent(q))) } }]\n"
         "    }\n"
         "    return results\n  }\n\n  function openMenu(")
  if "webSearch" not in s and old in s:
    write(menu_qml, s.replace(old, new, 1))

# --- URL shortcuts: type a name in the menu or launcher, open its URL -------------
# Shortcuts live in ~/.config/omarchy/url-shortcuts.json (managed with
# caelestia-url-shortcut) and match by name; a match is listed first.
def url_shortcut_block(owner):
  return '''
  // urlShortcuts: name -> URL pairs from ~/.config/omarchy/url-shortcuts.json
  property var urlShortcuts: ({})
  FileView {
    id: urlShortcutFile
    path: Quickshell.env("HOME") + "/.config/omarchy/url-shortcuts.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { OWNER.urlShortcuts = JSON.parse(urlShortcutFile.text()) } catch (e) { OWNER.urlShortcuts = ({}) } }
    onLoadFailed: OWNER.urlShortcuts = ({})
    onFileChanged: reload()
  }
  Process { id: urlOpener }
  function shortcutRows(q) {
    var needle = String(q || "").trim().toLowerCase()
    if (!needle) return []
    var found = []
    Object.keys(urlShortcuts).forEach(function(name) {
      var at = name.toLowerCase().indexOf(needle)
      if (at < 0) return
      var url = String(urlShortcuts[name])
      found.push({ rank: at === 0 ? 0 : 1, name: name, url: url })
    })
    found.sort(function(a, b) { return a.rank - b.rank || a.name.localeCompare(b.name) })
    return found.map(function(f) {
      return { addonRow: true, key: "url-" + f.name, label: f.name, detail: "Open " + f.url,
        glyph: "\\udb80\\udf37", tile: "#4f8ef7", ink: "#ffffff",
        run: function() {
          OWNER.host.view = "rest"
          urlOpener.command = ["bash", "-lc", "sleep 0.15; xdg-open '" + f.url.replace(/'/g, "'\\\\''") + "'"]
          urlOpener.startDetached()
        } }
    })
  }
'''.replace("OWNER", owner)

menu_qml = os.path.join(plugin, "views/menu/OmarchyMenu.qml")
if os.path.isfile(menu_qml):
  s = read(menu_qml)
  if "urlShortcuts" not in s:
    old = "  // ---------- Navigation ----------\n"
    old2 = "    var results = list.map(function(r) { r.key = r.itemId; return r })\n"
    if old in s and old2 in s:
      s = s.replace(old, url_shortcut_block("menu") + "\n" + old, 1)
      s = s.replace(old2, old2 + "    if (q) results = shortcutRows(q).concat(results)\n", 1)
      write(menu_qml, s)

launcher_qml = os.path.join(plugin, "views/launcher/AppLauncher.qml")
if os.path.isfile(launcher_qml):
  s = read(launcher_qml)
  old = "    return first.concat(results, last)\n  }\n  onChosen: function(entry) { if (entry.addonRow) entry.run(); else launch(entry) }\n"
  if "urlShortcuts" not in s and old in s:
    s = s.replace("    return first.concat(results, last)\n  }\n",
                  "    return shortcutRows(text).concat(first, results, last)\n  }\n", 1)
    anchor = "  // DesktopEntries changes when apps are installed or removed.\n"
    s = s.replace(anchor, url_shortcut_block("launcher") + "\n" + anchor, 1)
    write(launcher_qml, s)

# The menu entries that manage the shortcuts.
ext = os.path.expanduser("~/.config/omarchy/extensions/omarchy-menu.jsonc")
if os.path.isfile(ext):
  s = read(ext)
  if '"urls"' not in s:
    entries = ('  "urls": {"icon":"\\udb80\\udf37","label":"URL Shortcuts","aliases":["url","urls","shortcut","shortcuts","bookmarks"]},\n'
               '  "urls.add": {"icon":"+","label":"Add shortcut","action":"omarchy-launch-floating-terminal-with-presentation caelestia-url-shortcut add"},\n'
               '  "urls.remove": {"icon":"-","label":"Remove shortcut","action":"omarchy-launch-floating-terminal-with-presentation caelestia-url-shortcut remove"},\n'
               '  "urls.edit": {"icon":"\\udb80\\udd1f","label":"Edit shortcuts file","action":"omarchy-launch-editor ~/.config/omarchy/url-shortcuts.json"},\n')
    i = s.rindex("}")
    write(ext, s[:i].rstrip("\n") + "\n" + entries + s[i:])

# --- Tailscale devices view -------------------------------------------------------
ts_src = os.path.join(src, "tailscale")
if os.path.isdir(ts_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/tailscale")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(ts_src):
    shutil.copyfile(os.path.join(ts_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "tailscale"' not in s:
    entry = (
      '    { id: "tailscale", name: "Tailscale", icon: "\\U000f0337", color: "#4f8ef7", default: true, source: "tailscale/TailscaleAddon.qml",\n'
      '      description: "Your tailnet devices: who is online, their IPs and names (show tailscale)" },\n')
    marker = '    { id: "plugins", name: "Plugins"'
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; Tailscale not registered", file=sys.stderr)

# Menu entry for the Tailscale view.
if os.path.isfile(ext):
  s = read(ext)
  if '"trigger.tailscale"' not in s:
    entry = '  "trigger.tailscale": {"icon":"\\udb80\\udf37","label":"Tailscale","aliases":["tailscale","tailnet","devices","vpn"],"action":"omarchy-shell guilhermerisu.island show tailscale"},\n'
    i = s.rindex("}")
    write(ext, s[:i].rstrip("\n") + "\n" + entry + s[i:])

# --- emoji picker: glyph cache exhaustion ----------------------------------------
# Drawn at 128px, the emoji fill Qt's glyph cache after a little scrolling and
# searching, and from then on emoji come out blank until the shell restarts.
# 64px takes a quarter of the space and is still shrunk with a smooth layer.
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "font.pixelSize: 128" in s:
    s = s.replace("font.pixelSize: 128", "font.pixelSize: 64").replace("px(36) / 128", "px(36) / 64")
    write(emoji_qml, s)

# --- emoji picker: re-centre after the size change --------------------------------
# The cell offsets (7, 6) compensated for the 128px glyph's bearings; at 64px
# the emoji sat too far right and down, so they shrink with it.
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "pixelSize: 64" in s and "horizontalCenterOffset: 7\n" in s:
    s = s.replace("horizontalCenterOffset: 7\n", "horizontalCenterOffset: 2\n").replace("verticalCenterOffset: 6\n", "verticalCenterOffset: 2\n")
    write(emoji_qml, s)

# Final nudge: the emoji sat ~2px right of and below the highlight's centre.
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "horizontalCenterOffset: 2\n" in s:
    s = s.replace("horizontalCenterOffset: 2\n", "horizontalCenterOffset: 1\n").replace("verticalCenterOffset: 2\n", "verticalCenterOffset: 1\n")
    write(emoji_qml, s)

# One more nudge up and left: the picture's visible mass still looked low and right.
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "horizontalCenterOffset: 1\n" in s:
    s = s.replace("horizontalCenterOffset: 1\n", "horizontalCenterOffset: -1\n").replace("verticalCenterOffset: 1\n", "verticalCenterOffset: -1\n")
    write(emoji_qml, s)

# Asked for 2 screen px right and down from the previous spot (about 1.25 units).
if os.path.isfile(emoji_qml):
  s = read(emoji_qml)
  if "horizontalCenterOffset: -1\n" in s:
    s = s.replace("horizontalCenterOffset: -1\n", "horizontalCenterOffset: 0.25\n").replace("verticalCenterOffset: -1\n", "verticalCenterOffset: 0.25\n")
    write(emoji_qml, s)

# --- Show/hide key: really hide the island ---------------------------------------
# toggleAutoHide only flipped the "Hide automatically" settings, which hide the
# island when a tiled/fullscreen window is on screen, so on an empty or
# floating-only workspace the key did nothing. It now flips a plain hidden flag.
if os.path.isfile(island_qml):
  s = read(island_qml)
  if "forceHidden" not in s:
    s = s.replace(
      "      var on = !(root.settings.autoHideFullscreen && root.settings.autoHideTiling)\n"
      "      root.settings.autoHideFullscreen = on\n"
      "      root.settings.autoHideTiling = on\n"
      "      return on ? \"hidden\" : \"shown\"\n",
      "      root.forceHidden = !root.forceHidden\n"
      "      return root.forceHidden ? \"hidden\" : \"shown\"\n", 1)
    s = s.replace("  readonly property bool barHidden: barOffFlag.count > 0\n",
      "  readonly property bool barHidden: barOffFlag.count > 0\n  property bool forceHidden: false\n", 1)
    s = s.replace("        readonly property bool autoHideCondition: (\n",
      "        readonly property bool autoHideCondition: (\n          root.forceHidden ||\n", 1)
    write(island_qml, s)

# --- FileView reads that cannot fail ---------------------------------------------
# A shell that starts while an update is still replacing packages can load a
# FileView whose text() is not a function, which left the emoji picker,
# clipboard history, menu and launcher data empty until the next restart. Every
# read falls back to the underlying property the same function wraps.
import re
safe_re = re.compile(r'(?<![\w.])(?<!\? )([A-Za-z_]\w*File)\.text\(\)(?! :)')
for dirpath, _, names in os.walk(plugin):
  for name in names:
    if not name.endswith(".qml"):
      continue
    path = os.path.join(dirpath, name)
    orig = read(path)
    s = orig
    # (an earlier non-idempotent pass nested the guard twice; collapse that)
    s = re.sub(r'\(typeof (\w+)\.text === "function" \? \(typeof \1\.text === "function" \? \1\.text\(\) : \1\.__text\) : \1\.__text\)', r'(typeof \1.text === "function" ? \1.text() : \1.__text)', s)
    new = safe_re.sub(lambda m: '(typeof %s.text === "function" ? %s.text() : %s.__text)' % ((m.group(1),) * 3), s)
    if new != orig:
      write(path, new)

# --- Clipboard: a clear or delete must stick --------------------------------------
# Omarchy's clipboard plugin keeps its own copy of the history in memory and
# rewrites the whole file from it on every new copy, so whatever the Island
# cleared or deleted came back. The Island remembers what it removed and filters
# it out again whenever the file changes (something copied again is welcome
# back). No plugin restart: that froze the whole shell for a moment.
clip_qml = os.path.join(plugin, "views", "clipboard", "ClipboardList.qml")
watch_qml = os.path.join(plugin, "services", "ClipboardWatcher.qml")
if os.path.isfile(clip_qml) and os.path.isfile(watch_qml):
  s = read(clip_qml)
  orig = s
  # drop the earlier restart-the-plugin approach
  s = re.sub(r'  Process \{ id: upstreamSync \}\n  function syncUpstream\(clearSelection\) \{\n.*?\n  \}\n(?=  function clearAll)', '', s, flags=re.S)
  s = s.replace('    syncUpstream(true)\n', '')
  s = s.replace('; syncUpstream(false) }', ' }')
  if "forget(history.map" not in s:
    s = s.replace('    history = []\n    historyFile.setText("[]\\n")\n',
      '    host.clipboard.forget(history.map(function(e) { return ClipboardHistory.entryKey(e) }))\n'
      '    history = []\n    historyFile.setText("[]\\n")\n', 1)
  if "clipboard.forget([key])" not in s:
    plain = '      if (next.length !== fresh.length) historyFile.setText(JSON.stringify(next, null, 2) + "\\n")\n'
    braced = '      if (next.length !== fresh.length) { historyFile.setText(JSON.stringify(next, null, 2) + "\\n") }\n'
    tracked = '      if (next.length !== fresh.length) { host.clipboard.forget([key]); historyFile.setText(JSON.stringify(next, null, 2) + "\\n") }\n'
    s = s.replace(braced, tracked, 1).replace(plain, tracked, 1)
  if s != orig:
    write(clip_qml, s)
  w = read(watch_qml)
  if "function forget(" not in w:
    w = w.replace("  function historyChanged(raw) {\n",
      "  // Keys the Island cleared or deleted, kept out of the history file.\n"
      "  property var forgotten: ({})\n"
      "  function forget(keys) {\n"
      "    for (var i = 0; i < keys.length; i++) forgotten[keys[i]] = true\n"
      "  }\n"
      "  function historyChanged(raw) {\n", 1)
    w = w.replace("    var history = ClipboardHistory.parseHistory(raw)\n",
      "    var history = ClipboardHistory.parseHistory(raw)\n"
      "    // The first entry is the newest copy, so it may stay even if once removed.\n"
      "    if (history.length) delete forgotten[ClipboardHistory.entryKey(history[0])]\n"
      "    var kept = history.filter(function(e) { return !forgotten[ClipboardHistory.entryKey(e)] })\n"
      "    if (kept.length !== history.length) {\n"
      "      history = kept\n"
      "      watchHistoryFile.setText(JSON.stringify(kept, null, 2) + \"\\n\")\n"
      "    }\n", 1)
    w = w.replace("    watchChanges: true\n", "    watchChanges: true\n    atomicWrites: true\n", 1)
    write(watch_qml, w)

# --- where the island is, for the lock screen ----------------------------------------
# The Pill lock design starts its pill from the island exactly as it is when
# locking (media, a download, an agent...), not from the bare clock. The lock
# service asks for it over IPC just before it grabs the screen.
if os.path.isfile(island_qml):
  s = read(island_qml)
  orig = s
  if "property var caelestiaIslands" not in s:
    s = s.replace("  readonly property real uiScale: 0.7\n",
      "  readonly property real uiScale: 0.7\n"
      "  // caelestia: each screen's island shape, for lockGeometry().\n"
      "  property var caelestiaIslands: ({})\n", 1)
  # An earlier version set the island's own Component.onCompleted, which it already has.
  s = s.replace("          Component.onCompleted: root.caelestiaIslands[perScreen.modelData.name] = island\n", "")
  if "root.caelestiaIslands[perScreen.modelData.name] = island" not in s:
    s = s.replace("        Rectangle {\n          id: island\n",
      "        Rectangle {\n          id: island\n"
      "          Item { Component.onCompleted: root.caelestiaIslands[perScreen.modelData.name] = island }\n", 1)
  # older lockGeometry without view/pill: replace it
  s = s.replace("notch: !!root.settings.notch })\n", "notch: !!root.settings.notch,\n        view: root.view, pill: it.activePill ? String(it.activePill).split(\"(\")[0] : \"\", target: it.targetWidth * k })\n", 1)
  if "function lockGeometry" not in s:
    s = s.replace("    function showHistory(): string {",
      "    // caelestia: the island's shape on screen right now, in screen pixels.\n"
      "    function lockGeometry(): string {\n"
      "      var it = root.caelestiaIslands[root.outputName]\n"
      "      if (!it) return \"{}\"\n"
      "      var a = it.mapToItem(null, 0, 0), b = it.mapToItem(null, it.width, it.height)\n"
      "      var k = (b.x - a.x) / Math.max(1, it.width)\n"
      "      return JSON.stringify({ screen: root.outputName, x: a.x, y: a.y, w: b.x - a.x, h: b.y - a.y,\n"
      "        top: Math.max(0, it.topLeftRadius) * k, bottom: Math.max(0, it.radius) * k, notch: !!root.settings.notch,\n"
      "        view: root.view, pill: it.activePill ? String(it.activePill).split(\"(\")[0] : \"\", target: it.targetWidth * k })\n"
      "    }\n"
      "    function showHistory(): string {", 1)
  if s != orig:
    write(island_qml, s)

# The same, as a ShellIpc the lock service can call inside the shell: asking
# through omarchy-shell started a client on every lock, about 60 ms of delay.
if os.path.isfile(island_qml) and os.path.isfile("/usr/share/omarchy/shell/Commons/ShellIpc.qml"):
  s = read(island_qml)
  handler = '  IpcHandler {\n    target: "guilhermerisu.island"\n'
  squircle = 'import "components/Squircle.js" as Squircle\n'
  if 'target: "caelestia.island"' not in s and handler in s and squircle in s:
    s = s.replace(squircle, squircle + "import qs.Commons as OmarchyCommons  // caelestia\n", 1)
    s = s.replace(handler,
      "  // caelestia: lockGeometry() again, for callers inside the shell.\n"
      "  OmarchyCommons.ShellIpc {\n"
      '    target: "caelestia.island"\n'
      "    function lockGeometry(): string { return caelestiaIslandIpc.lockGeometry() }\n"
      "  }\n\n"
      '  IpcHandler {\n    id: caelestiaIslandIpc\n    target: "guilhermerisu.island"\n', 1)
    write(island_qml, s)

# --- a tighter resting pill ------------------------------------------------------------
# In pill style (not the notch) the idle island hugged the clock loosely; it
# now leaves an even margin either side of the time. The workspace pill's
# minimum follows it. The notch keeps its width.
if os.path.isfile(island_qml):
  s = read(island_qml)
  orig = s
  # The time sits a full end-radius in from where each round end begins;
  # tighter than that and the ends read as cut off.
  s = s.replace("(root.settings.notch ? 45 : -8)  // restWider", "(root.settings.notch ? 45 : 16)  // restWider")
  s = s.replace("(root.settings.notch ? 145 : 92) }", "(root.settings.notch ? 145 : 116) }")
  s = s.replace("            : 100 + clockExtra + 45  // restWider\n",
    "            : 100 + clockExtra + (root.settings.notch ? 45 : 16)  // restWider (caelestia: tighter as a pill)\n", 1)
  s = s.replace('property: "restingWidth"; value: island.clockExtra + 145 }',
    'property: "restingWidth"; value: island.clockExtra + (root.settings.notch ? 145 : 116) }', 1)
  if s != orig:
    write(island_qml, s)
ws_qml = os.path.join(plugin, "components", "WorkspacePill.qml")
if os.path.isfile(ws_qml):
  s = read(ws_qml)
  orig = s
  s = s.replace("(host.settings.notch ? 42 : 18)", "(host.settings.notch ? 42 : 30)")
  old = "  pillWidth: Math.max(host.workspaceIds.length * (slot + gap) + 42, host.restingWidth)\n"
  if s != orig and old not in s:
    write(ws_qml, s)
  if old in s:
    write(ws_qml, s.replace(old,
      "  // caelestia: as a pill, the dots get the same snug margin as the clock.\n"
      "  pillWidth: Math.max(host.workspaceIds.length * (slot + gap) + (host.settings.notch ? 42 : 30), host.restingWidth)\n", 1))

# --- pill style: room for the round ends ------------------------------------------------
# Pills lay their contents out from the island's edges (album art 8 in, a
# sound wave 16 in...), which suits the notch's square top corners; with the
# round ends of the pill style, those contents ran into the curve and the ends
# looked cut off. In pill style every live activity gets an inset either side
# and is that much wider. The workspace pill, centred and sized to match the
# clock, opts out.
if os.path.isfile(island_qml):
  s = read(island_qml)
  orig = s
  if "caelestiaPillInset" not in s:
    s = s.replace("  readonly property real uiScale: 0.7\n",
      "  readonly property real uiScale: 0.7\n"
      "  // caelestia: in pill style, how far live activities sit in from each end.\n"
      "  readonly property real caelestiaPillInset: settings.notch ? 0 : 8\n", 1)
    s = s.replace("            : activePill ? activePill.pillWidth + (activePill.keepsClock ? clockExtra : 0)\n",
      "            : activePill ? activePill.pillWidth + (activePill.keepsClock ? clockExtra : 0)\n"
      "              + (activePill.caelestiaNoInset ? 0 : 2 * root.caelestiaPillInset)\n", 1)
    s = s.replace("          Item {\n            id: pills\n            anchors.fill: parent\n",
      "          Item {\n            id: pills\n            anchors.fill: parent\n"
      "            anchors.leftMargin: active && !active.caelestiaNoInset ? root.caelestiaPillInset : 0\n"
      "            anchors.rightMargin: anchors.leftMargin\n", 1)
  if s != orig:
    write(island_qml, s)
pill_base = os.path.join(plugin, "components", "IslandPill.qml")
if os.path.isfile(pill_base):
  s = read(pill_base)
  if "caelestiaNoInset" not in s:
    write(pill_base, s.replace("  property bool keepsClock: false\n",
      "  property bool keepsClock: false\n"
      "  // caelestia: true to fill the island edge to edge even in pill style.\n"
      "  property bool caelestiaNoInset: false\n", 1))
if os.path.isfile(ws_qml):
  s = read(ws_qml)
  if "caelestiaNoInset" not in s:
    write(ws_qml, s.replace("  pillHeight: host.clockHeight\n",
      "  pillHeight: host.clockHeight\n  caelestiaNoInset: true\n", 1))

# --- face unlock (Glance) -----------------------------------------------------------
# An addon (addons/faceunlock) showing the face animation while glanced scans.
face_src = os.path.join(src, "faceunlock")
if os.path.isdir(face_src) and os.path.isfile(addons_qml):
  dest = os.path.join(plugin, "addons/faceunlock")
  os.makedirs(dest, exist_ok=True)
  for name in os.listdir(face_src):
    shutil.copyfile(os.path.join(face_src, name), os.path.join(dest, name))
  s = read(addons_qml)
  if 'id: "faceunlock"' not in s:
    entry = (
      '    { id: "faceunlock", name: "Face Unlock", icon: "\\U000f0c7b", color: "#30d158", default: true, source: "faceunlock/FaceUnlockAddon.qml",\n'
      '      description: "The face scan (Glance) on the island, for sudo and the lock screen" },\n')
    marker = "    // Before the timer, so a call holds the island over a countdown.\n"
    if marker in s:
      write(addons_qml, s.replace(marker, entry + marker, 1))
    else:
      print("patch-island: Addons.qml marker not found; face unlock not registered", file=sys.stderr)

# --- pill style: round pictures -----------------------------------------------------
# With the round-ended pill, the small pictures on it are circles too: album art
# (the media pill, its glance, satellite and capsule forms) and notification
# icons (the banner and the history). The notch keeps its rounded squares, and
# the open player keeps its square cover.
for rel, old, host, round_value in (
  ("components/MediaPill.qml", "    width: 30; height: 30; radius: 8\n", "media.host", "width / 2"),
  ("components/MediaSatellitePill.qml", "      radius: 5\n", "satellite.host", "width / 2"),
  ("components/GlanceBar.qml", "          radius: 4\n", "glanceBar.host", "width / 2"),
  ("components/HoverCapsules.qml", "        radius: 5\n        color: \"#2a2a2c\"\n", "capsules.host", "width / 2"),
  ("components/NotificationPill.qml", "    radius: height * 0.28\n", "host", "height / 2"),
  ("views/control-center/NotificationHistory.qml", "          width: 36; height: 36; radius: history.center.host.theme.radii.large\n",
   "history.center.host", "width / 2"),
):
  path = os.path.join(plugin, rel)
  if not os.path.isfile(path):
    continue
  s = read(path)
  if "caelestia: round in pill style" in s:
    continue
  if s.count(old) < 1:
    print("patch-island: picture radius not found in " + rel, file=sys.stderr)
    continue
  line = old.split("\n")[0]
  before, notch_value = line.rsplit("radius: ", 1)
  new_line = (before + "radius: " + host + ".settings.notch ? " + notch_value + " : " + round_value
              + "  // caelestia: round in pill style")
  write(path, s.replace(old, old.replace(line, new_line, 1), 1))

# --- pill style: the album art concentric with the pill's end ------------------------
# As far from the left edge as from the top and bottom (the pill layer is already
# inset by caelestiaPillInset, so that is taken off).
media_qml = os.path.join(plugin, "components/MediaPill.qml")
if os.path.isfile(media_qml):
  s = read(media_qml)
  old = "    anchors.left: parent.left\n    anchors.leftMargin: 8\n"
  if old in s:
    write(media_qml, s.replace(old,
      "    anchors.left: parent.left\n"
      "    anchors.leftMargin: media.host.settings.notch ? 8 : (parent.height - height) / 2 - media.host.caelestiaPillInset\n", 1))

# --- pill style: the notification icon as far from the left as from top and bottom ----
# 15 each way (a 54 icon in the 84 banner); the inset of the pill layer is taken
# off, and the action buttons stay lined up with the icon.
if os.path.isfile(pill_qml):
  s = read(pill_qml)
  orig = s
  s = s.replace("    anchors.left: parent.left\n    anchors.leftMargin: 15\n    anchors.verticalCenter: parent.verticalCenter\n",
    "    anchors.left: parent.left\n    anchors.leftMargin: 15 - host.caelestiaPillInset\n    anchors.verticalCenter: parent.verticalCenter\n", 1)
  s = s.replace("    anchors.leftMargin: 15\n    anchors.right: parent.right\n    anchors.rightMargin: 15\n",
    "    anchors.leftMargin: 15 - host.caelestiaPillInset\n    anchors.right: parent.right\n    anchors.rightMargin: 15 - host.caelestiaPillInset\n", 1)
  if s != orig:
    write(pill_qml, s)
