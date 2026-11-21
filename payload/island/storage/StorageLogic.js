.pragma library
// Pure logic for the storage card (the timeline/state machine and what to show; the drawing is the GPU shader in Dither/): the spec's timeline/state machine, the
// ordered-Bayer dither and the canvas drawing for the bar and its effects.
// Everything is in the card's design units (1168 x 686); callers scale.

var P = { jitter: 0.07, rate: 0.5, sparkle: 0.03, lit: 5.6, litA: 1.05, dotSize: 1.5, dotA: 0.2, bgScale: 1.4, glowIdle: 0.5, glowHover: 0.38, glowClip: true, glowScan: 0.25, litDim: 0.26, bgDim: 0.03, rimDim: 0.64, toneDim: 0.58, hoverBg: 0.16, dotDim: 0.11, hoverA: 0.55, hoverB: 0.26, scanShadow: 1.0, scanBlur: 26, glowScanBlur: 38, pRate: 220, pAlpha: 1.0, pSpread: 110, pBias: 0.62, headRange: 100, headPow: 1.3, wmRange: 44, wmPow: 0.75, wmMix: 1.0, headLine: 0.55 }
var BW = 1078, BH = 160, CELL = 7.2
var COLS = Math.ceil(BW / CELL), ROWS = Math.round(BH / CELL)
var CARD_W = 1168, CARD_H = 686
var BAR_X = 45, BAR_Y = 179
var LOOP = 18.67

var CATS = [
  { k: "apps",   n: "Apps",        c: [59, 130, 246],  tone: 0.42 },
  { k: "dev",    n: "Developer",   c: [34, 197, 94],   tone: 0.44 },
  { k: "photos", n: "Photos",      c: [236, 72, 153],  tone: 0.5 },
  { k: "movies", n: "Movies",      c: [139, 92, 246],  tone: 0.46 },
  { k: "docs",   n: "Documents",   c: [6, 182, 212],   tone: 0.44 },
  { k: "music",  n: "Music",       c: [234, 179, 8],   tone: 0.6 },
  { k: "sys",    n: "System data", c: [209, 213, 219], tone: 0.5 },
  { k: "caches", n: "Caches",      c: [249, 115, 22],  tone: 0.42 },
  { k: "trash",  n: "Trash",       c: [239, 68, 68],   tone: 0.34 }
]

// The reference's own numbers, used by the debug/demo mode.
// Bayer phase of each segment, as measured from the reference
var OFFS = [[0, 0], [3, 4], [0, 2], [1, 2], [3, 4], [0, 0], [3, 0], [1, 4], [0, 2]]
var PROFILE = {
  apps: [1.0, 0.438, 0.438, 0.438, 0.438, 0.438, 0.375, 0.375, 0.172, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.188, 1.0],
  dev: [1.0, 0.438, 0.375, 0.375, 0.359, 0.359, 0.359, 0.359, 0.188, 0.078, 0.078, 0.078, 0.141, 0.078, 0.078, 0.016, 0.016, 0.016, 0.016, 0.016, 0.172, 1.0],
  photos: [1.0, 0.453, 0.312, 0.312, 0.25, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.125, 0.219, 0.219, 0.219, 0.219, 0.219, 0.219, 0.219, 0.219, 0.25, 1.0],
  movies: [1.0, 0.484, 0.391, 0.391, 0.391, 0.469, 0.375, 0.375, 0.375, 0.375, 0.375, 0.375, 0.375, 0.375, 0.266, 0.266, 0.266, 0.266, 0.266, 0.266, 0.266, 1.0],
  docs: [1.0, 0.406, 0.344, 0.344, 0.312, 0.312, 0.312, 0.312, 0.312, 0.312, 0.25, 0.141, 0.141, 0.094, 0.094, 0.094, 0.094, 0.094, 0.125, 0.125, 0.141, 1.0],
  music: [1.0, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 0.06, 1.0],
  sys: [1.0, 0.266, 0.219, 0.219, 0.219, 0.312, 0.312, 0.375, 0.359, 0.359, 0.359, 0.359, 0.156, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.188, 1.0],
  caches: [1.0, 0.312, 0.125, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.047, 0.047, 0.203, 0.141, 0.141, 0.141, 0.141, 0.141, 0.172, 1.0],
  trash: [1.0, 0.453, 0.031, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.125, 0.125, 0.141, 0.141, 0.234, 0.234, 0.234, 0.234, 0.234, 1.0]
}

var TRASH_ARMED = (function () { var a = []; for (var i = 0; i < 22; i++) a.push(i === 0 || i === 21 ? 1 : 0.62); return a })()

var DEMO = {
  total: 512, used: 357.8,
  sizes: [52.6, 36.3, 58.6, 44.1, 41.7, 12.1, 34.2, 46.8, 31.4],
  descs: [
    "142 apps. Penrose Studio is the largest at 12.4 GB.",
    "Old simulators take 17.2 GB. Build output takes 8.1 GB.",
    "14,870 photos and 402 videos, all kept on this device.",
    "Screen recordings take 24.6 GB, most from this autumn.",
    "Your largest file is Northwind lookbook.psd at 3.8 GB.",
    "1,920 songs. Downloaded albums take 9.4 GB.",
    "Logs, local snapshots and swap. The system manages these.",
    "Apps rebuild these when they need them again.",
    "Things you already deleted. Empty it to free the space."
  ],
  cacheFreed: 45.6, trashFreed: 31.4,
  scanPaths: [[0, "/Applications/Northwind Mail.app"], [0.6, "/Applications/Utilities"], [0.95, "/Applications/Penrose Studio.app"], [1.5, "~/Code/sundial/.next/cache"], [2.0, "~/Movies/Penrose Library.prlib/Render files"], [2.4, "~/Movies/Exports"], [2.75, "~/Music/Library/Artwork"], [3.25, "~/Library/Caches/com.penrose.studio"], [3.75, "~/.Trash/Old exports"], [4.4, "/Library/Logs"]],
  clearPaths: ["~/Library/Caches/pnpm", "~/Library/Caches/Halftone/previews", "~/Library/Caches/com.penrose.studio", "~/Library/Caches/Halftone/previews", "~/Library/Caches/pnpm", "~/Library/Caches/Northwind Mail", "~/Library/Caches/com.penrose.studio", "~/Library/Caches/pnpm", "~/Library/Caches/com.apple.Safari", "~/Library/Caches/pnpm"],
  trashPaths: ["~/.Trash/Old exports", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/Old exports", "~/.Trash/Screen recording 2026-08-14.mov", "~/.Trash/atlas-backup.zip", "~/.Trash/atlas-backup.zip"]
}

var clamp = function (x, a, b) { a = a === undefined ? 0 : a; b = b === undefined ? 1 : b; return Math.min(b, Math.max(a, x)) }
var lerp = function (a, b, t) { return a + (b - a) * t }
var sstep = function (x) { x = clamp(x); return x * x * (3 - 2 * x) }
var pw = function (pts, t) {
  if (t <= pts[0][0]) return pts[0][1]
  for (var i = 1; i < pts.length; i++) {
    if (t <= pts[i][0]) { var a = pts[i - 1], b = pts[i]; return lerp(a[1], b[1], (t - a[0]) / (b[0] - a[0])) }
  }
  return pts[pts.length - 1][1]
}
var hash = function (n) { n = Math.sin(n * 127.1 + 311.7) * 43758.5453; return n - Math.floor(n) }

var SCAN_S = [[0,357.8],[0.25,137],[0.5,33.7],[0.62,4],[0.75,14.4],[1.0,30.3],[1.25,51.5],[1.5,69.7],[1.75,93.9],[2.0,125.4],[2.25,164.2],[2.5,206.1],[2.75,258.4],[3.0,291.9],[3.25,310.7],[3.5,319.3],[3.75,324.5],[4.0,337.2],[4.25,353.2],[4.5,357.3],[4.75,357.8]]
var CLEAR_S = [[11.9,357.8],[12.0,354.8],[12.25,348.8],[12.5,342.2],[12.75,336.4],[13.0,330.9],[13.25,325.8],[13.5,321.4],[13.75,317.7],[14.0,314.8],[14.25,313.0],[14.5,312.2]]
var TRASH_S = [[14.95,312.2],[15.0,312.2],[15.25,308.5],[15.5,303.4],[15.75,298.1],[16.0,293.8],[16.25,289.9],[16.5,286.3],[16.75,283.7],[17.0,281.6],[17.25,280.9],[17.5,280.8]]
var KEYS = [
  [0,     [0,0,0,0,0,0,0,0,0]],
  [28.9,  [26.9,.9,.1,.1,.4,0,.4,.1,0]],
  [88,    [52.6,11,11,4,7,0,2,.4,0]],
  [125.4, [52.6,31.2,15.2,6,8,.2,4,8.2,0]],
  [206.1, [52.6,36.1,43.9,15.3,25.9,.6,14.1,17.6,0]],
  [290.3, [52.6,36.3,56.9,38.1,35.7,10.9,24.1,35.8,0]],
  [357.8, [52.6,36.3,58.6,44.1,41.7,12.1,34.2,46.8,31.4]]
]
var HOVER = [[5.60,6.10,"apps"],[6.20,6.65,"movies"],[6.70,7.20,"sys"],[7.40,7.65,"dev"],[7.85,8.20,"docs"],[8.20,8.60,"caches"],[8.70,9.10,"photos"],[9.15,9.45,"caches"],[9.50,9.90,"docs"],[9.95,10.20,"photos"],[11.40,11.68,"caches"]]
var FADE = 0.12
// How dense the reference's dither is over its last seconds (measured from the video): the bar
// thins out as the clearing goes on. Only the still frames of the reference timeline use it.
var THIN = [[11.8, 1.0], [12.5, 0.97], [13.0, 0.94], [13.5, 0.89], [14.0, 0.83], [14.5, 0.72], [15.0, 0.69], [15.5, 0.58], [16.0, 0.5], [16.5, 0.44], [17.0, 0.36], [17.5, 0.33], [18.5, 0.33]]
var HOV_END = 10.45, BTN_HOV0 = 11.4, BTN_HOV1 = 11.8

// Category values at a given counter value (demo scale), as the reference shows them.
function keyValues(S) {
  var i = 1
  while (i < KEYS.length - 1 && S > KEYS[i][0]) i++
  var a = KEYS[i - 1], b = KEYS[i], k = clamp((S - a[0]) / (b[0] - a[0]))
  var v = [], sum = 0, j
  for (j = 0; j < 9; j++) { v.push(lerp(a[1][j], b[1][j], k)); sum += v[j] }
  if (sum === 0) sum = 1
  return { v: v, sum: sum }
}
function scanValues(S) {
  var kv = keyValues(S), out = []
  for (var j = 0; j < 9; j++) out.push(kv.v[j] * S / kv.sum)
  return out
}
// How far along each category is (0..1) at scan progress r (0..1), the reference's shape.
function scanShape(r) {
  var S = r * 357.8, kv = keyValues(S), out = []
  for (var j = 0; j < 9; j++) out.push(clamp(kv.v[j] * S / kv.sum / KEYS[KEYS.length - 1][1][j]))
  return out
}
// The reference's scan progress (counter as a share of the final) at T.
function scanProgress(T) { return clamp(pw(SCAN_S, T) / 357.8) }

function hoverW(T) {
  var w = {}
  for (var c = 0; c < CATS.length; c++) w[CATS[c].k] = 0
  for (var i = 0; i < HOVER.length; i++) {
    var h = HOVER[i]
    w[h[2]] = Math.max(w[h[2]], clamp((T - h[0]) / FADE) * clamp((h[1] + FADE - T) / FADE))
  }
  return w
}

// ctx: { sizes[9], total, used, cacheFreed, trashFreed }, scan: { vals[9] } for a real scan
function stateAt(T, D, scan, hover, clk) {
  T = ((T % LOOP) + LOOP) % LOOP
  var st = { T: T, vals: D.sizes.slice(), phase: "idle" }
  var fCache = D.cacheFreed, fTrash = D.trashFreed
  var cd = !!D.cacheDone, td = !!D.trashDone
  // what is already gone (the Trash goes first, then the caches; the reference video does it the other way round)
  if (cd) st.vals[7] -= fCache
  if (td) st.vals[8] -= fTrash
  var S = D.used - (cd ? fCache : 0) - (td ? fTrash : 0)
  var base = S
  if (T < 4.75) {
    st.phase = "scan"
    if (scan) { st.vals = scan.vals.slice(); S = 0; for (var q = 0; q < 9; q++) S += st.vals[q] }
    else { S = pw(SCAN_S, T); st.vals = scanValues(S) }
  }
  if (T >= 11.9 && T < 14.95 && !D.noClear) {
    st.phase = "clear"
    if (!cd) {
      var fc = fCache > 0 ? clamp((357.8 - pw(CLEAR_S, T)) / 45.6) : 1
      S = base - fCache * fc
      st.vals[7] = D.sizes[7] - fCache * fc
    }
  }
  if (T >= 14.95) {
    st.phase = "trash"
    if (!td) {
      var ft = fTrash > 0 ? clamp((312.2 - pw(TRASH_S, T)) / 31.4) : 1
      S = base - fTrash * ft
      st.vals[8] = Math.max(0, D.sizes[8] - fTrash * ft)
    }
  }
  st.S = S
  st.hover = hover; st.clk = clk
  var hm = 0
  for (var k in hover) hm = Math.max(hm, hover[k])
  st.hmax = hm
  return st
}
// Just the category values at T, for particles that spawn along the shrinking edge.
function valsAt(T, D) {
  T = ((T % LOOP) + LOOP) % LOOP
  var v = D.sizes.slice()
  if (T >= 11.9) { var fc = D.cacheFreed > 0 ? clamp((357.8 - pw(CLEAR_S, T)) / 45.6) : 1; v[7] = D.sizes[7] - D.cacheFreed * fc }
  if (T >= 14.95) { var ft = D.trashFreed > 0 ? clamp((312.2 - pw(TRASH_S, T)) / 31.4) : 1; v[7] = D.sizes[7] - D.cacheFreed; v[8] = Math.max(0, D.sizes[8] - D.trashFreed * ft) }
  return v
}

var mix = function (a, b, t) { return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t] }
var qc = function (c, a) { return Qt.rgba(c[0] / 255, c[1] / 255, c[2] / 255, a) }
var hex2 = function (v) { v = Math.max(0, Math.min(255, v | 0)); return (v < 16 ? "0" : "") + v.toString(16) }
var hexc = function (r, g, b) { return "#" + hex2(r) + hex2(g) + hex2(b) }
var rgba = function (c, a) { return "rgba(" + (c[0] | 0) + "," + (c[1] | 0) + "," + (c[2] | 0) + "," + a + ")" }

/* ---------- what the card shows at a given moment (everything but the canvases) ---------- */
// live: { on, dim, stage, hover } ; returns plain numbers/strings for the QML bindings.
function view(st, D, live, cats, ctxs) {
  var T = st.T, v = {}
  var hovering = live.on ? live.dim > 0.01 : ((T >= 5.4 && T < HOV_END) || (T >= BTN_HOV0 && T < BTN_HOV1))
  var dimmed = live.on ? live.dim : Math.max(clamp((T - 5.4) / 0.15) * (1 - clamp((T - 10.2) / 0.3)), clamp((T - 11.4) / 0.12) * (1 - clamp((T - 11.75) / 0.15)))
  st.dimAmt = dimmed
  v.hovering = hovering
  v.rows = []
  for (var i = 0; i < 9; i++) {
    var hv = hovering ? (st.hover[CATS[i].k] || 0) : 0
    var rd = dimmed * (1 - hv)      // how far this row is pushed back while another is lit
    v.rows.push({
      hv: hv,
      nameCol: hexc(lerp(lerp(223, 138, rd), 255, hv), lerp(lerp(224, 139, rd), 255, hv), lerp(lerp(227, 142, rd), 255, hv)),
      valCol: hexc(lerp(lerp(130, 86, rd), 139, hv), lerp(lerp(130, 87, rd), 140, hv), lerp(lerp(133, 90, rd), 143, hv)),
      icon: lerp(lerp(0.75, 0.41, rd), 1, hv), info: hv
    })
  }
  var busy = live.on ? (live.stage === "scan" || live.stage === "settle" || live.stage === "clear" || live.stage === "trash") : ((T < 4.75) || (T >= 11.9 && T < 14.5) || (T >= 14.95 && T < 17.5))
  v.busy = busy
  v.rescanO = busy ? 0.42 : 0.82
  v.rescanRot = busy ? (T * 360) % 360 : 0

  var idleO = 0
  if (T >= 4.85 && T < 5.35) idleO = 0.55 * sstep((T - 4.85) / 0.15) * (1 - sstep((T - 5.1) / 0.2))
  if (T >= 10.4 && T < 11.45) idleO = sstep((T - 10.4) / 0.15) * (1 - sstep((T - 11.2) / 0.2))
  if (live.on) idleO = ((live.stage === "idle1" || live.stage === "idle2" || live.stage === "done") && !((D.lastKind === "trash" || D.lastKind === "caches") || (D.cacheDone && live.stage === "idle2"))) ? (1 - Math.min(1, live.dim)) : 0
  v.idleO = idleO

  var scanO = 0, label = "Calculating", path = ""
  var sp = D.scanPaths, cp = D.clearPaths, tp = D.trashPaths
  if (T < 4.75) {
    scanO = 1 - sstep((T - 4.6) / 0.15)
    if (live.scanPath !== undefined && live.scanPath !== null) path = live.scanPath
    else for (var q = 0; q < sp.length; q++) if (T >= sp[q][0]) path = sp[q][1]
  } else if (T >= 11.8 && T < 14.5) {
    label = "Clearing caches"
    var ci = Math.min(9, Math.floor((T - 12.0) / 0.25)); if (ci < 0) ci = 0
    path = cp.length ? cp[ci % cp.length] : ""
    scanO = sstep((T - 11.8) / 0.2) * (1 - sstep((T - 14.4) / 0.1))
  } else if (T >= 14.95 && T < 17.45) {
    label = "Emptying the Trash"
    var ti = Math.max(0, Math.min(9, Math.floor((T - 15.0) / 0.25)))
    path = tp.length ? tp[ti % tp.length] : ""
    scanO = (0.45 + 0.55 * sstep((T - 14.95) / 0.2)) * (1 - sstep((T - 17.35) / 0.12))
  }
  v.scanO = scanO; v.scanLabel = label; v.scanPath = path

  var fo = 0, fa = "", fb = ""
  var dn = (D.cacheDone ? D.cacheFreed : 0) + (D.trashDone ? D.trashFreed : 0)
  var availNow = D.total - D.used + dn
  if (T >= 14.45 && T < 14.95) { fo = sstep((T - 14.45) / 0.2) * (1 - sstep((T - 14.85) / 0.1)); fa = "Freed " + D.cacheFreed.toFixed(1) + " GB."; fb = (availNow + D.cacheFreed).toFixed(1) + " GB available" }
  else if (T >= 17.45) { fo = sstep((T - 17.45) / 0.12); fa = "Freed " + D.trashFreed.toFixed(1) + " GB."; fb = (availNow + D.cacheFreed + D.trashFreed).toFixed(1) + " GB available" }
  if (live.on) {
    var free = 1 - Math.min(1, live.dim)
    var kind = D.lastKind
    var freedNow = (live.stage === "idle1" || live.stage === "idle2" || live.stage === "done") && (kind === "trash" || kind === "caches" || (D.cacheDone && live.stage === "idle2"))
    if (live.stage === "idle2" && D.cacheDone) kind = "caches"
    if (freedNow) { var amt = kind === "trash" ? D.trashFreed : D.cacheFreed; fo = free; fa = "Freed " + amt.toFixed(1) + " GB."; fb = availNow.toFixed(1) + " GB available" }
    else fo = 0
  }
  v.freedO = fo; v.freedA = fa; v.freedB = fb
  v.availIdle = availNow.toFixed(1) + " GB available"

  var ms = 0, mc = 0, mt = 0, md = 0, bc = 0, bt = 0
  if (T < 4.2) ms = 1
  else if (T < 4.7) { var k1 = sstep((T - 4.2) / 0.5); ms = 1 - k1; mc = k1; bc = k1 }
  else if (T < 11.85) { mc = 1; bc = 1 }
  else if (T < 14.45) { mc = 1; bc = lerp(1, 0.38, sstep((T - 11.85) / 0.15)) }
  else if (T < 14.8) { var k2 = sstep((T - 14.45) / 0.3); mc = 1 - k2; bc = (1 - k2) * 0.38; mt = k2; bt = k2 }
  else if (T < 15.0) { mt = 1; bt = lerp(1, 0.38, sstep((T - 14.95) / 0.05)) }
  else if (T < 17.4) { mt = 1; bt = 0.38 }
  else { var k3 = sstep((T - 17.4) / 0.2); mt = 1 - k3; bt = 0.38 * (1 - k3); md = k3 }
  v.ms = ms; v.mc = mc; v.mt = mt; v.md = md; v.bc = bc; v.bt = bt
  v.counter = st.S.toFixed(1) + " GB"
  return v
}


/* ---------- what the GPU bar and particles are told ---------- */
// Segment layout and the global look for Dither/DitherBar.qml at this moment.
function shaderState(st, D) {
  var T = st.T, hov = st.hover, dim = st.dimAmt || 0
  var ppg = BW / D.total, x = 0, segs = []
  var boost = 1 + 0.4 * (1 - sstep((T - 4.2) / 1.1)) * (T < 5.4 ? 1 : 0)
  var armed = T >= 14.3 && T < 17.5
  var breath0 = 1
  for (var i = 0; i < 9; i++) {
    var w = st.vals[i] * ppg, h = hov[CATS[i].k] || 0
    var breath = st.clk > 0 ? (0.8 + 0.2 * Math.sin(6.283 * (st.clk / 6.5 + i * 0.37))) / 0.8 : (T >= 11.8 ? pw(THIN, T) : 1)
    if (i === 0) breath0 = breath
    var f = breath * lerp(1, P.toneDim, dim * (1 - h)) * boost
    var ph = OFFS[i][0] * 8 + OFFS[i][1] + (i === 8 && armed ? 64 : 0)
    segs.push({ x0: x, x1: x + w, h: h, f: f, c: CATS[i].c, ph: ph, w: w })
    x += w
  }
  var phase = st.phase, headKind = 0, headX = 0, headAmt = 0
  if (phase === "scan") { headKind = 1; headX = x; headAmt = 1 - sstep((T - 4.1) / 0.65) }
  else if (phase === "clear" && T < 14.45) { headKind = 2; headX = segs[7].x1; headAmt = 1 }
  else if (phase === "trash" && T < 17.35) { headKind = 3; headX = segs[8].x1; headAmt = 1 }
  return { segs: segs, fillW: x, dim: dim, headKind: headKind, headX: headX, headAmt: headAmt,
           dotMul: Math.min(1, Math.max(0, (breath0 - 0.2) / 0.8)) }
}
// Where the drain's dust is (bar design units), or null while nothing drains.
function particleState(T, D, segs) {
  if (T >= 15.0 && T < 18.4 && D.trashFreed > 0.05 && !D.trashDone && segs[8].w > 0.6)
    return { kind: 2, t0: 15.0, t1: 17.3, segment: segs[8] }
  if (T >= 11.9 && T < 15.4 && D.cacheFreed > 0.05 && !D.cacheDone && !D.noClear && segs[7].w > 0.6)
    return { kind: 1, t0: 11.9, t1: 14.3, segment: segs[7] }
  return null
}
