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

# --- Lock-in from the desktop -------------------------------------------------
# A lock surface can't see what is under it, so just before locking the service
# grabs each output with grim into $XDG_RUNTIME_DIR/caelestia-lock (tmpfs, 0700)
# and hands the design `desktopPath`, which it animates away from. The lock
# never waits on the grab for more than 350 ms, and the files go on unlock.
# The island's shape at that moment goes in island.json beside the grabs.
SHOT_CMD_V1 = ('umask 077; d="$1"; shift; rm -rf "$d"; mkdir -p "$d"; '
               'for o in "$@"; do grim -t ppm -o "$o" "$d/$o.ppm.part" && mv "$d/$o.ppm.part" "$d/$o.ppm" & done; wait')
SHOT_CMD_V2 = ('umask 077; d="$1"; shift; rm -rf "$d"; mkdir -p "$d"; '
            'omarchy-shell guilhermerisu.island lockGeometry >"$d/island.json" 2>/dev/null & '
            'for o in "$@"; do grim -t ppm -o "$o" "$d/$o.ppm.part" && mv "$d/$o.ppm.part" "$d/$o.ppm" & done; wait')
# Each lock's grabs get their own names, so images can be cached and shared
# between the surface and the design without ever showing an old one.
SHOT_CMD = ('umask 077; d="$1"; n="$2"; shift 2; rm -rf "$d"; mkdir -p "$d"; '
            'omarchy-shell guilhermerisu.island lockGeometry >"$d/island.json" 2>/dev/null & '
            'for o in "$@"; do grim -t ppm -o "$o" "$d/$o-$n.ppm.part" && mv "$d/$o-$n.ppm.part" "$d/$o-$n.ppm" & done; wait')

patch(os.path.join(plugin, "LockHost.qml"), [
    ("property string desktopPath",
     "  property bool unlockPlayback: false  // caelestia: unlock hand-off\n",
     "  property bool unlockPlayback: false  // caelestia: unlock hand-off\n"
     "  property string desktopPath: \"\"  // caelestia: the desktop at lock time\n"),
    ('"unlockPlayback", "desktopPath"',
     '"displayFont", "unlockPlayback"]',
     '"displayFont", "unlockPlayback", "desktopPath"]'),
])

patch(os.path.join(plugin, "Service.qml"), [
    ("desktopShotDir",
     "  function requestSessionLock() {\n",
     "  // caelestia: the desktop as it was just before locking, for designs that\n"
     "  // animate in from it. Private tmpfs, removed on unlock.\n"
     "  readonly property string desktopShotDir: (Quickshell.env(\"XDG_RUNTIME_DIR\") || \"/tmp\") + \"/caelestia-lock\"\n"
     "  property bool desktopShotTaken: false\n"
     "  property bool desktopShotOk: false\n"
     "  Process {\n"
     "    id: desktopShotProc\n"
     "    onExited: function(code) { if (!root.desktopShotTaken) root.desktopShotOk = code === 0; root.desktopShotDone() }\n"
     "  }\n"
     "  Timer { id: desktopShotGuard; interval: 350; onTriggered: root.desktopShotDone() }\n"
     "  function desktopShotDone() {\n"
     "    if (root.desktopShotTaken) return\n"
     "    desktopShotGuard.stop()\n"
     "    root.desktopShotTaken = true\n"
     "    root.requestSessionLock()\n"
     "  }\n"
     "  function desktopShotFor(scr) {\n"
     "    return root.desktopShotOk && scr ? root.desktopShotDir + \"/\" + scr.name + \".ppm\" : \"\"\n"
     "  }\n"
     "  function clearDesktopShot() {\n"
     "    root.desktopShotTaken = false\n"
     "    root.desktopShotOk = false\n"
     "    Quickshell.execDetached([\"rm\", \"-rf\", root.desktopShotDir])\n"
     "  }\n"
     "  function requestSessionLock() {\n"),
    ("if (!root.desktopShotTaken) {",
     "    pendingSessionLock = false\n    pendingSessionLockTimer.stop()\n    sessionLock.locked = true\n",
     "    if (!root.desktopShotTaken) {\n"
     "      if (!desktopShotProc.running) {\n"
     f"        desktopShotProc.command = [\"bash\", \"-c\", {SHOT_CMD_V1!r}, \"_\", root.desktopShotDir]\n"
     "          .concat(Quickshell.screens.map(function(s) { return s.name }))\n"
     "        desktopShotProc.running = true\n"
     "        desktopShotGuard.restart()\n"
     "      }\n"
     "      return\n"
     "    }\n"
     "    pendingSessionLock = false\n    pendingSessionLockTimer.stop()\n    sessionLock.locked = true\n"),
    ("root.desktopShotOk = false\n    lockRequested = true",
     "    lockRequested = true\n    displayBlanked = false\n",
     "    root.desktopShotTaken = false\n    root.desktopShotOk = false\n    lockRequested = true\n    displayBlanked = false\n"),
    ("root.clearDesktopShot()\n    logEvent(\"unlocked\")",
     "    sessionLock.locked = false\n    logEvent(\"unlocked\")\n",
     "    sessionLock.locked = false\n    root.clearDesktopShot()\n    logEvent(\"unlocked\")\n"),
    ("id: lockSurface",
     "    WlSessionLockSurface {\n      color: Color.background\n",
     "    WlSessionLockSurface {\n      id: lockSurface\n      color: Color.background\n"),
    ("desktopPath: root.desktopShotFor",
     "        unlockPlayback: root.unlockOutro\n",
     "        unlockPlayback: root.unlockOutro\n        desktopPath: root.desktopShotFor(lockSurface.screen)\n"),
])
patch(os.path.join(plugin, "Service.qml"), [
    ("lockGeometry", repr(SHOT_CMD_V1), repr(SHOT_CMD_V2)),
])

# Named grabs, and the grab shown on the lock surface while the design loads
# (before, the surface's plain background flashed for a few frames).
patch(os.path.join(plugin, "Service.qml"), [
    ("desktopShotSerial", repr(SHOT_CMD_V2) + ', "_", root.desktopShotDir]',
     repr(SHOT_CMD) + ', "_", root.desktopShotDir, root.nextDesktopShotSerial()]'),
    ("function nextDesktopShotSerial",
     "  function desktopShotFor(scr) {\n"
     "    return root.desktopShotOk && scr ? root.desktopShotDir + \"/\" + scr.name + \".ppm\" : \"\"\n",
     "  property double desktopShotSerial: 0\n"
     "  function nextDesktopShotSerial() { root.desktopShotSerial = Date.now(); return String(root.desktopShotSerial) }\n"
     "  function desktopShotFor(scr) {\n"
     "    return root.desktopShotOk && scr ? root.desktopShotDir + \"/\" + scr.name + \"-\" + root.desktopShotSerial + \".ppm\" : \"\"\n"),
    ("id: lockHost",
     "      LockHost {\n        anchors.fill: parent\n",
     "      // caelestia: the desktop grab, until the design has drawn.\n"
     "      Image {\n"
     "        anchors.fill: parent\n"
     "        visible: !lockHost.ready\n"
     "        source: lockHost.desktopPath ? \"file://\" + lockHost.desktopPath : \"\"\n"
     "        asynchronous: false\n"
     "        cache: true\n"
     "      }\n"
     "      LockHost {\n        id: lockHost\n        anchors.fill: parent\n"),
])

# Show the grab first, then build the design. Building it (and drawing its
# first frame) takes over half a second, and until the lock surface has drawn,
# the live desktop stays on screen: a video kept playing, then the grab, older
# by all that time, came up and it jumped back. Now the surface's first frame
# is the grab alone (a few ms old), and the design is built behind it. The
# grab sits above LockHost's own fallback screen while the design loads, but
# never once a design has failed to load.
OLD_GRAB_IMAGE = (
    "      // caelestia: the desktop grab, until the design has drawn.\n"
    "      Image {\n"
    "        anchors.fill: parent\n"
    "        visible: !lockHost.ready\n"
    "        source: lockHost.desktopPath ? \"file://\" + lockHost.desktopPath : \"\"\n"
    "        asynchronous: false\n"
    "        cache: true\n"
    "      }\n")
NEW_GRAB_IMAGE = (
    "      // caelestia: the desktop grab, shown first and until the design has drawn.\n"
    "      property string grabShownFor: \"\"\n"
    "      readonly property bool designMayLoad: !lockHost.desktopPath || grabShownFor === lockHost.desktopPath\n"
    "      Image {\n"
    "        id: lockGrab\n"
    "        anchors.fill: parent\n"
    "        z: 1\n"
    "        visible: !lockHost.ready && lockHost.loadError.length === 0 && !lockGrabGuard.expired\n"
    "        source: lockHost.desktopPath ? \"file://\" + lockHost.desktopPath : \"\"\n"
    "        asynchronous: false\n"
    "        cache: true\n"
    "        Connections {\n"
    "          target: lockGrab.Window.window\n"
    "          ignoreUnknownSignals: true\n"
    "          function onFrameSwapped() { if (lockGrab.status === Image.Ready) lockSurface.grabShownFor = lockHost.desktopPath }\n"
    "        }\n"
    "        // Never hold the design back for long, nor cover a design that never shows.\n"
    "        Timer { interval: 150; running: lockHost.desktopPath.length > 0; onTriggered: lockSurface.grabShownFor = lockHost.desktopPath }\n"
    "        Timer { id: lockGrabGuard; property bool expired: false; interval: 4000; running: lockHost.desktopPath.length > 0; onRunningChanged: if (running) expired = false; onTriggered: expired = true }\n"
    "      }\n")
patch(os.path.join(plugin, "Service.qml"), [
    ("grabShownFor", OLD_GRAB_IMAGE, NEW_GRAB_IMAGE),
    ("designPath: lockSurface.designMayLoad",
     "        designPath: root.activeDesignPath\n        fallbackPath: root.fallbackDesignPath\n        backgroundPath",
     "        designPath: lockSurface.designMayLoad ? root.activeDesignPath : \"\"\n        fallbackPath: root.fallbackDesignPath\n        backgroundPath"),
])
patch(os.path.join(plugin, "Service.qml"), [
    ("onRunningChanged: if (running) expired = false",
     "running: lockHost.desktopPath.length > 0; onTriggered: expired = true }",
     "running: lockHost.desktopPath.length > 0; onRunningChanged: if (running) expired = false; onTriggered: expired = true }"),
])

# Lock straight away. The stock service always waited 500 ms for the screens
# to settle before locking, for monitors coming and going (lid, suspend,
# hotplug); on an ordinary SUPER + L that was half a second of the desktop
# still moving before the lock, and the grab (taken at the end of it) no
# longer matched the moment the key was pressed. Now it only waits when the
# screens changed in the last 1.5 s.
patch(os.path.join(plugin, "Service.qml"), [
    ("lastScreensChangeAt",
     "  function queueSessionLock() {\n    pendingSessionLock = true\n",
     "  property double lastScreensChangeAt: 0  // caelestia\n"
     "  function queueSessionLock() {\n    pendingSessionLock = true\n"
     "    if (Date.now() - root.lastScreensChangeAt > 1500 && hasRealScreen()) {\n"
     "      root.requestSessionLock()\n"
     "      if (!pendingSessionLockTimer.running) pendingSessionLockTimer.start()\n"
     "      return\n"
     "    }\n"),
    ("root.lastScreensChangeAt = Date.now()",
     "    function onScreensChanged() {\n      root.requestSessionLock()\n",
     "    function onScreensChanged() {\n      root.lastScreensChangeAt = Date.now()\n      root.requestSessionLock()\n"),
])

# A face unlock plays its tick in the pill before the outro, so the guard that
# unlocks anyway allows for it.
patch(os.path.join(plugin, "Service.qml"), [
    ("interval: 2000; onTriggered: root.finishUnlock()",
     "id: unlockOutroGuard; interval: 900; onTriggered: root.finishUnlock()",
     "id: unlockOutroGuard; interval: 2000; onTriggered: root.finishUnlock()"),
])

# --- Face unlock on request ---------------------------------------------------------
# A design asks with faceRequested() (Pill: the spacebar). The service runs one
# Glance scan and unlocks only if it exits 0, which it does solely for a
# recognised face; anything else counts a failure and the password is still
# there. This replaces pam_glance in the password stack, which scanned on every
# password too.
patch(os.path.join(plugin, "LockHost.qml"), [
    ("property bool faceAuthenticating",
     "  property string desktopPath: \"\"  // caelestia: the desktop at lock time\n",
     "  property string desktopPath: \"\"  // caelestia: the desktop at lock time\n"
     "  property bool faceAuthenticating: false  // caelestia: face unlock\n"
     "  property int faceFailures: 0\n"),
    ('"faceAuthenticating", "faceFailures"',
     '"unlockPlayback", "desktopPath"]',
     '"unlockPlayback", "desktopPath", "faceAuthenticating", "faceFailures"]'),
])

patch(os.path.join(plugin, "Service.qml"), [
    ("function startFace()",
     "  function startFingerprint() {\n",
     "  // caelestia: face unlock (Glance), run only when asked for.\n"
     "  readonly property string faceCtl: root.home + \"/.local/share/glance/bin/glancectl\"\n"
     "  property bool faceConfigured: false\n"
     "  property bool faceAuthenticating: false\n"
     "  property int faceFailures: 0\n"
     "  Process {\n"
     "    id: faceCheck\n"
     "    running: true\n"
     "    command: [\"test\", \"-x\", root.faceCtl]\n"
     "    onExited: function(code) { root.faceConfigured = code === 0 }\n"
     "  }\n"
     "  Process {\n"
     "    id: faceProc\n"
     "    command: [root.faceCtl, \"authenticate\", \"--json\"]\n"
     "    onExited: function(code) { root.faceDone(code === 0) }\n"
     "  }\n"
     "  Timer { id: faceGuard; interval: 20000; onTriggered: { root.faceDone(false); faceProc.running = false } }\n"
     "  function startFace() {\n"
     "    if (!lockRequested || !root.locked || !root.faceConfigured || root.unlockOutro\n"
     "        || root.authenticatingPassword || root.faceAuthenticating || faceProc.running) return\n"
     "    runWake()\n"
     "    failureMessage = \"\"\n"
     "    root.faceAuthenticating = true\n"
     "    faceGuard.restart()\n"
     "    faceProc.running = true\n"
     "  }\n"
     "  function faceDone(recognised) {\n"
     "    // A scan that was cancelled (unlocked, or a new lock) counts for nothing.\n"
     "    if (!root.faceAuthenticating) return\n"
     "    faceGuard.stop()\n"
     "    root.faceAuthenticating = false\n"
     "    if (!lockRequested) return\n"
     "    if (recognised) root.beginUnlock()\n"
     "    else root.faceFailures += 1\n"
     "  }\n"
     "  function stopFace() {\n"
     "    faceGuard.stop()\n"
     "    root.faceAuthenticating = false\n"
     "    root.faceFailures = 0\n"
     "    faceProc.running = false\n"
     "    faceCheck.running = true\n"
     "  }\n"
     "  function startFingerprint() {\n"),
    ("root.stopFace()",
     "    fingerprintRetryTimer.stop()\n    if (passwordPam.active) passwordPam.abort()\n",
     "    fingerprintRetryTimer.stop()\n    root.stopFace()\n    if (passwordPam.active) passwordPam.abort()\n"),
    ("faceConfigured: root.faceConfigured",
     "        desktopPath: root.desktopShotFor(lockSurface.screen)\n",
     "        desktopPath: root.desktopShotFor(lockSurface.screen)\n"
     "        faceConfigured: root.faceConfigured\n"
     "        faceAuthenticating: root.faceAuthenticating\n"
     "        faceFailures: root.faceFailures\n"
     "        onFaceRequested: root.startFace()\n"),
])


# --- Locking at once --------------------------------------------------------------
# Everything between the key and the first frame of the animation:
# * the island's shape is asked for inside the shell, not through an
#   omarchy-shell call that took longer than the grab itself;
# * SUPER + L also reaches the service as a Hyprland global shortcut, without
#   waiting for a script to start;
# * a design is compiled once per version of its content (see below).
SHOT_CMD_FAST = ('umask 077; d="$1"; n="$2"; g="$3"; shift 3; rm -rf "$d"; mkdir -p "$d"; '
            'printf %s "$g" >"$d/island.json"; '
            'for o in "$@"; do grim -t ppm -o "$o" "$d/$o-$n.ppm.part" && mv "$d/$o-$n.ppm.part" "$d/$o-$n.ppm" & done; wait')
patch(os.path.join(plugin, "Service.qml"), [
    ("root.islandGeometry()]",
     repr(SHOT_CMD) + ', "_", root.desktopShotDir, root.nextDesktopShotSerial()]',
     repr(SHOT_CMD_FAST) + ', "_", root.desktopShotDir, root.nextDesktopShotSerial(), root.islandGeometry()]'),
    ("function islandGeometry",
     "  property double desktopShotSerial: 0\n",
     "  // The island's shape right now; nothing if the island can't say.\n"
     "  function islandGeometry() {\n"
     "    try { var r = IpcRegistry.call(\"caelestia.island\", \"lockGeometry\", []); return r.ran ? r.output : \"\" }\n"
     "    catch (e) { return \"\" }\n"
     "  }\n"
     "  property double desktopShotSerial: 0\n"),
    ('name: "lock"\n    description',
     "  IpcHandler {\n    target: \"lock\"\n",
     "  // caelestia: SUPER + L straight from Hyprland. The script bound to the same\n"
     "  // key runs too, arrives later and finds the screen already locking.\n"
     "  GlobalShortcut {\n"
     "    appid: \"caelestia\"\n"
     "    name: \"lock\"\n"
     "    description: \"Lock screen\"\n"
     "    onPressed: if (!root.locked) root.beginLock()\n"
     "  }\n\n"
     "  IpcHandler {\n    target: \"lock\"\n"),
])

# The first lock after the shell starts also loads what the design imports
# (~170 ms of waiting), so that happens in the background shortly after boot.
patch(os.path.join(plugin, "Service.qml"), [
    ("root.prewarmDesign()",
     "    onTriggered: { warmup.active = true; root.prefetchActiveMedia() }\n",
     "    onTriggered: { warmup.active = true; root.prefetchActiveMedia(); root.prewarmDesign() }\n"),
    ("function prewarmDesign",
     "  function prefetchActiveMedia() {\n",
     "  // caelestia: kept, so what it loaded stays loaded.\n"
     "  property var warmDesign: null\n"
     "  function prewarmDesign() {\n"
     "    if (root.activeDesignPath) root.warmDesign = Qt.createComponent(encodeURI(\"file://\" + root.activeDesignPath), Component.Asynchronous)\n"
     "  }\n"
     "  function prefetchActiveMedia() {\n"),
])

# A design is compiled from the text just read, wrapped in a Component, which
# the service keeps: later locks only create it, and an edited file is a new
# text, so it is compiled afresh. (An earlier version asked the engine to cache
# by URL; the shell went on showing the first version it had loaded.)
UPSTREAM_CREATE = "      var created = Qt.createQmlObject(code, stage, fileUrl(livePath))\n"
URL_CACHE = (
    "      // caelestia: compiled once per version of the file. If that fails, the\n"
    "      // line after it fails too, and says why.\n"
    "      var component = Qt.createComponent(fileUrl(livePath) + \"?v=\" + Qt.md5(code))\n"
    "      var created = component.status === Component.Ready ? component.createObject(stage) : null\n"
    "      if (!created) created = Qt.createQmlObject(code, stage, fileUrl(livePath))\n")
lock_host = os.path.join(plugin, "LockHost.qml")
if os.path.isfile(lock_host):
    s = open(lock_host).read()
    if URL_CACHE in s:
        open(lock_host + ".tmp", "w").write(s.replace(URL_CACHE, UPSTREAM_CREATE))
        os.replace(lock_host + ".tmp", lock_host)

patch(lock_host, [
    ("property var designStore",
     "  property int faceFailures: 0\n",
     "  property int faceFailures: 0\n"
     "  property var designStore: null  // caelestia: where compiled designs are kept\n"),
    ("function createDesign(",
     "  function rebuild() {\n",
     "  // caelestia: from the kept Component for exactly this text, or null.\n"
     "  function createDesign(code) {\n"
     "    if (!designStore) return null\n"
     "    try {\n"
     "      var key = Qt.md5(livePath + \"\\n\" + code)\n"
     "      var component = designStore.designComponents[key]\n"
     "      if (!component) {\n"
     "        // The root element becomes the Component's, on the same line.\n"
     "        var wrapped = code.replace(/^([A-Z]\\w*\\s*\\{)/m, \"Component { $1\") + \"\\n}\\n\"\n"
     "        component = designStore.compileDesign(wrapped, fileUrl(livePath))\n"
     "        designStore.designComponents[key] = component\n"
     "      }\n"
     "      return component.createObject(stage)\n"
     "    } catch (e) { return null }  // compiled plainly instead, which says why\n"
     "  }\n\n"
     "  function rebuild() {\n"),
    ("createDesign(code) ||",
     UPSTREAM_CREATE,
     "      var created = createDesign(code) || Qt.createQmlObject(code, stage, fileUrl(livePath))\n"),
])
patch(os.path.join(plugin, "Service.qml"), [
    ("property var designComponents",
     "  property var warmDesign: null\n",
     "  property var warmDesign: null\n"
     "  property var designComponents: ({})  // compiled designs, by their text\n"
     "  // Compiled here, not by the lock surface: a Component stops working once\n"
     "  // whatever made it is gone.\n"
     "  function compileDesign(code, url) { return Qt.createQmlObject(code, root, url) }\n"),
    ("designStore: root",
     "        onFaceRequested: root.startFace()\n",
     "        onFaceRequested: root.startFace()\n"
     "        designStore: root\n"),
])
