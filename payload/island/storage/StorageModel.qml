import QtQuick
import Quickshell
import Quickshell.Io

// What the storage card shows, measured on this machine in the background (storage-scan.sh:
// df, du, pacman, find), so the UI never waits on it. Everything here is read-only.
//
// Clearing caches and emptying the Trash only play their animation with the real numbers:
// "Clear caches" really clears ~/.cache (`deleteCaches`); "Empty Trash" really empties the Trash (`deleteTrash`).
Item {
  id: model

  // Show the reference video's own numbers instead of this machine's (for comparing renders).
  property bool demo: false

  // ===== DELETE SWITCH =====================================================================
  // false: "Clear caches" / "Empty Trash" are animation only. Flip to true to really delete.
  readonly property bool deleteCaches: true    // really empties ~/.cache
  readonly property bool deleteTrash: true     // really empties the Trash
  // =========================================================================================

  readonly property string scriptPath: decodeURIComponent(String(Qt.resolvedUrl("storage-scan.sh")).replace("file://", ""))
  readonly property real cacheLeftover: 0.026   // the share of the caches an app would rebuild at once

  property real totalBytes: 0
  property real usedBytes: 0
  property var bytes: [0, 0, 0, 0, 0, 0, 0, 0, 0]       // measured so far, per category
  property var facts: ["", "", "", "", "", "", "", "", ""]
  property var cachePaths: []
  property var trashPaths: []
  property bool scanning: false
  property string scanPath: ""
  property var pathLog: []   // [path, bytes measured by the end of it], to replay the scan's path line
  property real scannedAt: 0
  property bool hasData: false
  property var finalSizes: [0, 0, 0, 0, 0, 0, 0, 0, 0]  // GB, once a scan has finished

  readonly property real used: usedBytes / 1e9
  // Scale applied while the measured parts would overshoot what the disk says is used (compressed
  // filesystems report less than du adds up); System data takes the rest at the end.
  readonly property real sumOthers: { var s = 0; for (var i = 0; i < 9; i++) if (i !== 6) s += bytes[i]; return s }
  readonly property real fit: usedBytes > 0 && sumOthers > usedBytes * 0.96 ? usedBytes * 0.96 / sumOthers : 1
  // GB per category as it stands (live during a scan, final afterwards)
  readonly property var partial: {
    if (!scanning && hasData) return finalSizes
    var out = []
    for (var i = 0; i < 9; i++) out.push(bytes[i] * fit / 1e9)
    return out
  }
  readonly property real progress: {
    if (!scanning) return hasData ? 1 : 0
    if (usedBytes <= 0) return 0
    var s = 0
    for (var i = 0; i < 9; i++) s += bytes[i] * fit
    return Math.max(0, Math.min(0.995, s / usedBytes))
  }

  // The path being measured when the scan was `frac` (0..1) of the way through, for replays.
  function pathAt(frac) {
    if (!pathLog.length) return ""
    var total = pathLog[pathLog.length - 1][1], target = frac * total
    for (var i = 0; i < pathLog.length; i++) if (pathLog[i][1] >= target) return pathLog[i][0]
    return pathLog[pathLog.length - 1][0]
  }

  function fmt(gb) { return gb >= 10 ? gb.toFixed(1) : gb.toFixed(1) }

  function descFor(i) {
    var f = facts[i]
    if (f) return f
    return ["", "", "", "", "", "", "", "", ""][i] || "Nothing measured here yet."
  }

  readonly property var dataset: {
    var sz = hasData ? finalSizes : partial
    var d = []
    for (var i = 0; i < 9; i++) d.push(descFor(i))
    var tot = totalBytes / 1e9
    return {
      total: tot > 0 ? tot : 512, used: used,
      sizes: sz, descs: d,
      cacheFreed: sz[7] * (1 - cacheLeftover), trashFreed: sz[8],
      scanPaths: [], clearPaths: cachePaths, trashPaths: trashPaths
    }
  }

  // ---- scanning ----
  // What a real deletion removed, applied to the kept measurement the next time the card starts (not while
  // its animation is still showing the old numbers), so reopening shows the new sizes without measuring again.
  property var pendingDeleted: []
  function flushDeleted() {
    if (!pendingDeleted.length || !hasData) { pendingDeleted = []; return }
    var f = finalSizes.slice(), freed = 0
    for (var i = 0; i < pendingDeleted.length; i++) {
      if (pendingDeleted[i] === "trash") { freed += f[8]; f[8] = 0 }
      else if (pendingDeleted[i] === "caches") { var left = f[7] * cacheLeftover; freed += f[7] - left; f[7] = left }
    }
    usedBytes = Math.max(0, usedBytes - freed * 1e9)
    finalSizes = f
    pendingDeleted = []
  }

  function rescan(force) {
    if (demo) return
    if (scanning) return
    if (!force && hasData && Date.now() - scannedAt < 10 * 60 * 1000) return   // recent: replay from memory
    bytes = [0, 0, 0, 0, 0, 0, 0, 0, 0]
    facts = ["", "", "", "", "", "", "", "", ""]
    cachePaths = []; trashPaths = []
    scanPath = ""
    pathLog = []
    scanning = true
    scanner.running = true
  }

  function finish() {
    var b = bytes.slice()
    var usedB = usedBytes
    var others = 0, i
    for (i = 0; i < 9; i++) if (i !== 6) others += b[i]
    if (usedB <= 0) usedB = others + b[6]
    var f = others > usedB * 0.96 ? usedB * 0.96 / others : 1
    var out = []
    var sum = 0
    for (i = 0; i < 9; i++) { if (i === 6) { out.push(0); continue } var g = b[i] * f / 1e9; out.push(g); sum += g }
    out[6] = Math.max(0, usedB / 1e9 - sum)      // System data: everything else on the disk
    usedBytes = usedB
    finalSizes = out
    hasData = true
    scannedAt = Date.now()
    scanning = false
    scanPath = ""
  }

  Process {
    id: scanner
    command: ["bash", model.scriptPath]
    stdout: SplitParser {
      onRead: function(line) {
        var sp = line.indexOf(" ")
        var tag = sp < 0 ? line : line.slice(0, sp), rest = sp < 0 ? "" : line.slice(sp + 1)
        if (tag === "T") { var p = rest.split(" "); model.totalBytes = parseFloat(p[0]) || 0; model.usedBytes = parseFloat(p[1]) || 0 }
        else if (tag === "P") model.scanPath = rest
        else if (tag === "A") {
          var q = rest.split(" "), idx = parseInt(q[0]), n = parseFloat(q[1]) || 0
          var nb = model.bytes.slice(); nb[idx] = (nb[idx] || 0) + n; model.bytes = nb
          var tot = 0; for (var z = 0; z < 9; z++) tot += nb[z]
          model.pathLog.push([model.scanPath, tot])
        } else if (tag === "F") {
          var r = rest.indexOf(" "), fi = parseInt(rest.slice(0, r)), ft = rest.slice(r + 1)
          var nf = model.facts.slice(); nf[fi] = ft; model.facts = nf
        } else if (tag === "C") model.cachePaths = model.cachePaths.concat([rest])
        else if (tag === "R") model.trashPaths = model.trashPaths.concat([rest])
        else if (tag === "E") model.finish()
      }
    }
    onExited: function(code) { if (model.scanning) model.finish() }
  }

  // ---- the two actions ----
  signal deleted(string kind)
  function clearCaches() {
    console.log("storage: Clear caches (" + (deleteCaches ? "REAL: emptying ~/.cache" : "stubbed: nothing deleted") + ")")
    runDelete("caches")
  }
  function emptyTrash() {
    console.log("storage: Empty Trash (" + (deleteTrash ? "REAL: emptying the Trash" : "stubbed: nothing deleted") + ")")
    runDelete("trash")
  }
  property string deleting: ""
  function runDelete(kind) {
    if (kind === "caches" && !deleteCaches) return
    if (kind === "trash" && !deleteTrash) return
    deleting = kind
    // caches: everything inside ~/.cache (apps rebuild it) except Spotify's and Spicetify's, which hold settings; the folder itself stays. /var/cache needs root and is left alone.
    if (kind === "caches") deleter.command = ["bash", "-c", 'find "$HOME/.cache" -mindepth 1 -maxdepth 1 ! -iname "*spotify*" ! -iname "*spicetify*" -exec rm -rf -- {} + 2>/dev/null; true']
    else deleter.command = ["bash", "-c", 'gio trash --empty 2>/dev/null; find "$HOME/.local/share/Trash/files" "$HOME/.local/share/Trash/info" -mindepth 1 -delete 2>/dev/null; true']
    deleter.running = true
  }
  Process { id: deleter; onExited: { var k = model.deleting; model.deleting = ""; model.deleted(k) } }
}
