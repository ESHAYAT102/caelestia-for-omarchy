#!/usr/bin/env python3
"""Unlock hand-off for the Lock Designs plugin (idempotent; re-run after updates).

The plugin drops the lock screen the moment PAM says yes, so a design never
gets to animate out. caelestia's Pill design runs its lock-in backwards on
unlock (the clock flies back into the pill), so for that design the service
raises `unlockPlayback`, waits for the design's `unlockFinished()`, and only
then unlocks; a guard timer unlocks anyway if the design never answers.

usage: patch-lock-designs.py <plugin dir>
"""
import os, sys

plugin = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    "~/.config/omarchy/plugins/io.github.smoothpixels.lock-designs")
OUTRO_DESIGNS = '["my-pill"]'

def patch(path, steps):
    if not os.path.isfile(path):
        return
    s = open(path).read()
    orig = s
    for marker, old, new in steps:
        if marker in s:
            continue
        if old not in s:
            print(f"patch-lock-designs: {os.path.basename(path)}: anchor not found, skipped: {old[:50]!r}", file=sys.stderr)
            continue
        s = s.replace(old, new, 1)
    if s != orig:
        tmp = path + ".tmp"
        open(tmp, "w").write(s)
        os.replace(tmp, path)

patch(os.path.join(plugin, "LockHost.qml"), [
    ("property bool unlockPlayback",
     "  property bool videoPlaying: true\n",
     "  property bool videoPlaying: true\n  property bool unlockPlayback: false  // caelestia: unlock hand-off\n"),
    ('"displayFont", "unlockPlayback"',
     '"twelveHour", "displayFont"]',
     '"twelveHour", "displayFont", "unlockPlayback"]'),
])

patch(os.path.join(plugin, "Service.qml"), [
    ("function beginUnlock()",
     "  function finishUnlock() {\n",
     "  // caelestia: designs that animate out get to finish before the unlock.\n"
     "  property bool unlockOutro: false\n"
     "  Timer { id: unlockOutroGuard; interval: 900; onTriggered: root.finishUnlock() }\n"
     "  function beginUnlock() {\n"
     f"    if ({OUTRO_DESIGNS}.indexOf(root.activeDesignId) === -1 || root.unlockOutro) {{ root.finishUnlock(); return }}\n"
     "    root.unlockOutro = true\n"
     "    unlockOutroGuard.restart()\n"
     "  }\n"
     "  function finishUnlock() {\n"
     "    root.unlockOutro = false\n"
     "    unlockOutroGuard.stop()\n"),
    ("if (result === PamResult.Success) root.beginUnlock()",
     "if (result === PamResult.Success) root.finishUnlock()",
     "if (result === PamResult.Success) root.beginUnlock()"),
    ("if (result === PamResult.Success) beginUnlock()",
     "if (result === PamResult.Success) finishUnlock()",
     "if (result === PamResult.Success) beginUnlock()"),
    ("unlockPlayback: root.unlockOutro",
     "        displayFont: root.displayFont\n        onPasswordTextEdited",
     "        displayFont: root.displayFont\n        unlockPlayback: root.unlockOutro\n        onUnlockFinished: root.finishUnlock()\n        onPasswordTextEdited"),
])
