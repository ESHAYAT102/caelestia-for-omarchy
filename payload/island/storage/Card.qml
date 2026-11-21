pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "StorageLogic.js" as L
import "Dither"

// The storage view shows the used/total header, an info line, a
// nine-segment ordered-dither bar, a 3x3 legend and a footer that suggests
// clearing caches and the Trash. Drawn in the design's own units (1168 x 686) times `s`.
//
//   mode "demo"  the reference video's own numbers, timeline and texts
//   mode "real"  the numbers, paths and facts in `model` (see StorageModel)
//   demoT >= 0   a still of the reference timeline at that time (for comparing)
Item {
  id: root
  property real s: 1
  property string mode: "real"
  property var model: null
  property real demoT: -1
  property bool active: true
  property bool showShadow: false
  property var params: ({})
  onParamsChanged: { for (var key in params) L.P[key] = params[key]; bar.look = Object.assign({}, L.P) }
  readonly property real dpr: Screen.devicePixelRatio
  readonly property real k: s * dpr
  readonly property bool still: demoT >= 0
  readonly property var dset: mode === "demo" || !model ? L.DEMO : model.dataset
  // what has already been cleared this round (the Trash goes first, then the caches)
  property bool cacheDone: false
  property bool trashDone: false
  property string lastKind: ""

  width: L.CARD_W * s
  height: L.CARD_H * s

  // ---- live state ----
  property string stage: "scan"
  property real stageE: 0
  property real tNow: 0.6
  property real clk: 0
  property var hoverW: ({})
  property real dim: 0
  property string hoverRow: ""
  property string hoverBar: ""
  property string hoverBtn: ""
  property var displayedShares: [0, 0, 0, 0, 0, 0, 0, 0, 0]
  property real reveal: 0
  property var st: null
  property var v: null
  property var segs: []

  function resetHover() {
    var w = {}
    for (var i = 0; i < 9; i++) w[L.CATS[i].k] = 0
    hoverW = w; dim = 0
  }
  function setStage(name) { stage = name; stageE = 0 }
  function startScan(force) {
    displayedShares = [0, 0, 0, 0, 0, 0, 0, 0, 0]; reveal = 0
    tNow = mode === "demo" ? 0.6 : 0.62
    setStage("scan")
    if (model && mode === "real") model.rescan(!!force)
  }
  function settled() { return stage === "idle1" || stage === "idle2" || stage === "done" }
  function afterScanStage() {
    if (mode === "demo") return "idle1"
    if (dset.trashFreed > 0.05) return "idle2"      // the Trash is offered first
    if (dset.cacheFreed > 0.05) return "idle1"
    return "done"
  }
  onActiveChanged: if (active) { if (!still) startScan() }
  Component.onCompleted: { resetHover(); if (still) tick(0); else if (active) startScan() }
  onDemoTChanged: if (still) tick(0)

  // once the caches really are gone, measure again so the card shows what is left
  property bool rescanAfterClear: false
  Connections {
    target: root.model
    ignoreUnknownSignals: true
    function onDeleted(kind) {
      if (root.stage === "clear" || root.stage === "trash") root.rescanAfterClear = true; else root.startScan(true)
    }
  }

  function advance(dt) {
    stageE += dt
    if (stage === "scan") {
      if (mode === "demo") {
        tNow = 0.6 + stageE
        if (tNow >= 4.8) { setStage("idle1"); tNow = 8 }
      } else {
        // follows the real measurement, at the reference's pace at best
        var tl = L.scanProgress(0.62 + stageE)
        var p = model ? model.progress : 0
        reveal = Math.max(reveal, Math.min(tl, p))
        tNow = Math.min(0.62 + stageE, 4.05)
        var finished = model && !model.scanning && reveal >= 0.995
        var target = finished ? dset.sizes : model ? model.partial : []
        var shape = L.scanShape(reveal)
        var next = [], distance = 0
        for (var i = 0; i < 9; i++) {
          next[i] = (target[i] || 0) / dset.total * (finished ? 1 : shape[i])
          distance += Math.abs(next[i] - displayedShares[i])
        }
        // Limit the combined movement even when several measurements arrive together.
        var blend = distance > 0 ? Math.min(1, dt * 0.5 / distance, 1 - Math.exp(-dt / 0.16)) : 1
        if (distance * L.BW < 0.2) blend = 1
        for (var j = 0; j < 9; j++) next[j] = displayedShares[j] + (next[j] - displayedShares[j]) * blend
        displayedShares = next
        if (finished && blend === 1) { setStage("settle"); tNow = 4.1 }
      }
    } else if (stage === "settle") {
      tNow = 4.1 + stageE
      if (tNow >= 4.8) { var nx = afterScanStage(); setStage(nx); tNow = nx === "idle1" ? 8 : nx === "idle2" ? 14.9 : 17.6 }
    } else if (stage === "clear") {
      tNow = 11.85 + stageE
      if (tNow >= 14.9) {
        if (rescanAfterClear) { rescanAfterClear = false; startScan(true) }
        else { cacheDone = true; lastKind = "caches"; var n2 = (mode === "demo") ? "idle2" : "done"; setStage(n2); tNow = n2 === "idle2" ? 14.9 : 17.6 }
      }
    } else if (stage === "trash") {
      tNow = 14.95 + stageE
      if (tNow >= 17.55) { if (rescanAfterClear) { rescanAfterClear = false; startScan(true) } else { trashDone = true; lastKind = "trash"; var n3 = (mode !== "demo" && dset.cacheFreed > 0.05) ? "idle1" : "done"; setStage(n3); tNow = n3 === "idle1" ? 8 : 17.6 } }
    } else if (stage === "idle1") tNow = 8
    else if (stage === "idle2") tNow = 14.9
    else if (stage === "done") tNow = 17.6
  }

  function tick(dt) {
    clk += dt
    var live = { on: !still, dim: dim, stage: stage, scanPath: null }
    var scanArg = null
    if (!still) {
      advance(dt)
      var key = settled() ? (hoverBtn || hoverBar || hoverRow) : ""
      var kk = 1 - Math.exp(-dt / 0.07), w = {}
      for (var i = 0; i < 9; i++) { var c = L.CATS[i].k; w[c] = (hoverW[c] || 0) + ((c === key ? 1 : 0) - (hoverW[c] || 0)) * kk }
      hoverW = w
      dim += ((key ? 1 : 0) - dim) * (1 - Math.exp(-dt / 0.09))
      live.dim = dim
      if (mode === "real" && stage === "scan") {
        var vals = []
        for (var j = 0; j < 9; j++) vals.push(displayedShares[j] * dset.total)
        scanArg = { vals: vals }
      } else if (mode === "real" && stage === "settle") scanArg = { vals: dset.sizes.slice() }
      if (mode === "real" && model && (stage === "scan" || stage === "settle")) live.scanPath = model.scanning ? model.scanPath : model.pathAt(stage === "settle" ? 1 : reveal)
    }
    var T = still ? demoT : tNow
    var hover = still ? L.hoverW(T) : hoverW
    var DF = Object.assign({}, dset, still ? { cacheDone: T >= 14.9, trashDone: T >= 17.55 } : { cacheDone: cacheDone, trashDone: trashDone, lastKind: lastKind, noClear: stage === "idle2" && !cacheDone && mode !== "demo" })
    var st1 = L.stateAt(T, DF, scanArg, hover, still ? 0 : clk)
    var v1 = L.view(st1, DF, live)
    st = st1; v = v1
    var sh = L.shaderState(st1, DF)
    segs = sh.segs
    bar.segs = sh.segs; bar.dim = sh.dim; bar.headKind = sh.headKind; bar.headX = sh.headX
    bar.time = still ? demoT : shimmerT
    bar.headAmt = sh.headAmt; bar.fillW = sh.fillW; bar.dotMul = sh.dotMul
    var ps = L.particleState(T, DF, sh.segs)
    if (ps) { parts.kind = ps.kind; parts.t0 = ps.t0; parts.t1 = ps.t1; parts.xStart = ps.segment.x1; parts.categoryWidth = ps.segment.w; parts.time = T }
    else parts.kind = 0
    if (!still) {
      var moving = Math.abs(dim - (settled() && (hoverBtn || hoverBar || hoverRow) ? 1 : 0)) > 0.004
      for (var z = 0; z < 9 && !moving; z++) { var wk = L.CATS[z].k, tg = (settled() && (hoverBtn || hoverBar || hoverRow) === wk) ? 1 : 0; if (Math.abs((hoverW[wk] || 0) - tg) > 0.004) moving = true }
      animating = stage === "scan" || stage === "settle" || stage === "clear" || stage === "trash" || moving
    }
  }
  // Frame-driven only while something moves (a scan, the drain, a hover easing): at rest nothing runs, the
  // scene graph has nothing to redraw and the card costs no CPU or GPU. Hover wakes it.
  property bool animating: true
  // The shimmer's clock, in 1/16 s steps so the dither crawls rather than flickers. Runs only while the card
  // is open; it repaints the bar 16 times a second and nothing else.
  property real shimmerT: 0
  Timer {
    interval: 62; repeat: true; running: root.active && !root.still
    onTriggered: { root.shimmerT += 1 / 16; bar.time = root.shimmerT }
  }
  onHoverRowChanged: animating = true
  onHoverBarChanged: animating = true
  onHoverBtnChanged: animating = true
  onStageChanged: animating = true
  FrameAnimation {
    running: root.active && !root.still && root.animating
    onTriggered: root.tick(Math.min(0.1, frameTime))
  }

  // ---- fonts ----
  FontLoader { source: Qt.resolvedUrl("fonts/Inter-Regular.ttf") }
  FontLoader { source: Qt.resolvedUrl("fonts/Inter-Medium.ttf") }
  FontLoader { source: Qt.resolvedUrl("fonts/Inter-SemiBold.ttf") }

  readonly property real baseS: root.s
  function fmt(x) { return x.toFixed(1) + " GB" }
  function px(x) { return x * s }

  // ---- header ----
  SText { id: tv; s: root.s; px: 41.8; weight: Font.Medium; spacing: -1.1; x: 44 * root.s; baselineY: 84.7
    color: "#fff"; text: root.v ? root.v.counter : ""; font.features: ({ "tnum": 1 }) }
  SText { s: root.s; px: 25; spacing: -0.1; x: tv.x + tv.adv + 12 * root.s; baselineY: 85.4; color: "#87878a"
    text: "of " + Math.round(root.dset.total) + " GB used" }

  // rescan
  Item {
    id: rescan
    readonly property bool on: root.mode === "demo" ? root.settled() : root.settled()
    SText { id: rescanText; s: root.s; px: 23.4; baselineY: 77.5; x: 1124 * root.s - adv
      opacity: root.v ? root.v.rescanO : 0.82
      color: rescanArea.containsMouse && rescan.on ? "#e4e5e8" : "#c8c9cd"; text: "Rescan" }
    Item {
      id: rescanIcon
      x: rescanText.x - (13.5 + 28) * root.s; y: 55.5 * root.s
      width: 28; height: 28
      scale: root.s; transformOrigin: Item.TopLeft
      Shape {
        width: 28; height: 28
        rotation: root.v ? root.v.rescanRot : 0
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeColor: rescan.on ? (rescanArea.containsMouse ? "#ffffff" : "#e0e1e5") : "#a0a2a8"
          strokeWidth: 3
          fillColor: "transparent"
          capStyle: ShapePath.RoundCap
          joinStyle: ShapePath.RoundJoin
          PathSvg { path: "M23 11 A9.4 9.4 0 1 0 22.6 18 M23 4 V11 H16" }
        }
      }
    }
    MouseArea {
      id: rescanArea
      x: rescanIcon.x; y: 54 * root.s; width: 1124 * root.s - rescanIcon.x; height: 30 * root.s
      hoverEnabled: true; enabled: rescan.on
      cursorShape: rescan.on ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: root.startScan(true)
    }
  }

  // ---- info line ----
  Item {
    id: info
    x: 45 * root.s; y: 108 * root.s; width: root.width - 2 * x; height: 30 * root.s
    // one row per category, shown while hovered
    Repeater {
      model: 9
      delegate: Row {
        id: irow
        required property int index
        readonly property real o: root.v ? root.v.rows[index].info : 0
        opacity: o; visible: o > 0.004
        Item { width: 28 * root.s; height: 30 * root.s
          Image { width: 28 * root.s; height: 28 * root.s; y: 1 * root.s; source: Qt.resolvedUrl("icons/" + L.CATS[irow.index].k + ".svg"); sourceSize: Qt.size(28 * root.k, 28 * root.k) } }
        Item { width: 10 * root.s; height: 1 }
        SText { id: inm; s: root.s; px: 23; weight: Font.Medium; baselineY: 23; color: "#f1f2f4"; text: L.CATS[irow.index].n }
        Item { width: 12 * root.s; height: 1 }
        SText { id: isz; s: root.s; px: 22.6; baselineY: 23; color: "#8b8d92"; text: root.st ? root.fmt(root.st.vals[irow.index]) : "" }
        Item { width: 19 * root.s; height: 1 }
        SText { s: root.s; px: 22.5; baselineY: 23; color: "#8b8d92"; text: root.dset.descs[irow.index]
          width: Math.max(0, info.width - x) / scale
          elide: Text.ElideRight }
      }
    }
    // idle
    SText { s: root.s; px: 22.5; baselineY: 23; color: "#848589"; text: root.v ? root.v.availIdle : ""
      opacity: root.v ? root.v.idleO : 0; visible: opacity > 0.004 }
    // scanning / clearing
    Row {
      opacity: root.v ? root.v.scanO : 0; visible: opacity > 0.004
      SText { id: scl; s: root.s; px: 23; weight: Font.Medium; baselineY: 23; color: "#f1f2f4"; text: root.v ? root.v.scanLabel : "" }
      Item { width: 14 * root.s; height: 1 }
      SText { s: root.s; px: 20.7; baselineY: 22; color: "#6a6c71"; font.family: "JetBrainsMono Nerd Font"; text: root.v ? root.v.scanPath : ""
          width: Math.max(0, info.width - x) / scale
          elide: Text.ElideRight }
    }
    // freed
    Row {
      opacity: root.v ? root.v.freedO : 0; visible: opacity > 0.004
      Item { width: 26 * root.s; height: 30 * root.s
        Image { x: -2 * root.s; width: 30 * root.s; height: 30 * root.s; y: 0; source: Qt.resolvedUrl("icons/check.svg"); sourceSize: Qt.size(30 * root.k, 30 * root.k) } }
      Item { width: 14 * root.s; height: 1 }
      SText { s: root.s; px: 23.2; weight: Font.Medium; baselineY: 23; color: "#f1f2f4"; text: root.v ? root.v.freedA : "" }
      Item { width: 9 * root.s; height: 1 }
      SText { s: root.s; px: 22.7; baselineY: 23; color: "#8b8d92"; text: root.v ? root.v.freedB : "" }
    }
  }

  // ---- the bar: one fragment shader (Dither/), plus a mouse area for hovering its segments ----
  property bool dbgBar: true
  property bool dbgParts: true
  DitherBar {
    id: bar
    visible: root.dbgBar
    s: root.s
    look: Object.assign({}, L.P)
    x: (L.BAR_X - margin) * root.s; y: (L.BAR_Y - margin) * root.s
  }
  MouseArea {
    x: L.BAR_X * root.s; y: L.BAR_Y * root.s; width: L.BW * root.s; height: L.BH * root.s
    hoverEnabled: true
    onPositionChanged: function(m) {
      var x = m.x / root.s, hit = ""
      for (var i = 0; i < root.segs.length; i++) { var g = root.segs[i]; if (g.w > 0.6 && x >= g.x0 && x < g.x1) { hit = L.CATS[i].k; break } }
      root.hoverBar = hit
    }
    onExited: root.hoverBar = ""
  }

  // ---- legend ----
  Repeater {
    model: 9
    delegate: Item {
      id: it
      required property int index
      readonly property int col: index % 3
      readonly property int row: Math.floor(index / 3)
      readonly property var rv: root.v ? root.v.rows[index] : null
      x: (33 + col * 370) * root.s; y: (378 + row * 55) * root.s
      width: 362 * root.s; height: 51 * root.s
      Rectangle { anchors.fill: parent; radius: 15 * root.s; color: "#242528"; opacity: it.rv ? it.rv.hv : 0; antialiasing: true }
      Image { x: 16 * root.s; y: 11.5 * root.s; width: 28 * root.s; height: 28 * root.s
        source: Qt.resolvedUrl("icons/" + L.CATS[it.index].k + ".svg"); sourceSize: Qt.size(28 * root.k, 28 * root.k)
        opacity: it.rv ? it.rv.icon : 0.75 }
      SText { x: 59 * root.s; s: root.s; px: 23.2; baselineY: 33.5; color: it.rv ? it.rv.nameCol : "#9d9fa4"
        text: L.CATS[it.index].n }
      SText { id: itv; s: root.s; px: 23; spacing: -0.2; baselineY: 32.9; color: it.rv ? it.rv.valCol : "#686a6f"
        text: root.st ? root.fmt(root.st.vals[it.index]) : ""; x: it.width - 22 * root.s - adv }
      MouseArea { anchors.fill: parent; hoverEnabled: true; enabled: root.settled()
        onEntered: root.hoverRow = L.CATS[it.index].k
        onExited: if (root.hoverRow === L.CATS[it.index].k) root.hoverRow = "" }
    }
  }

  // ---- footer ----
  Rectangle { x: 0; y: 571 * root.s; width: 1168 * root.s; height: Math.max(1, root.s); color: "#202124" }
  Item {
    id: foot
    y: 571 * root.s; width: 1168 * root.s; height: 115 * root.s
    // looking for things
    Item { opacity: root.v ? root.v.ms : 0; visible: opacity > 0.004
      Image { id: spinner; x: 46 * root.s; y: (616 - 571) * root.s; width: 27 * root.s; height: 27 * root.s
        source: Qt.resolvedUrl("icons/spin.svg"); sourceSize: Qt.size(27 * root.k, 27 * root.k)
        RotationAnimator on rotation { from: 0; to: 360; duration: 1000; loops: Animation.Infinite; running: spinner.visible }
      }
      SText { s: root.s; px: 22.5; x: 88 * root.s; baselineY: 637.5 - 571; color: "#6f7176"; text: "Looking for things you can clear" }
    }
    // caches
    Item { opacity: root.v ? root.v.mc : 0; visible: opacity > 0.004
      Image { x: 46 * root.s; y: 45 * root.s; width: 27 * root.s; height: 27 * root.s; source: Qt.resolvedUrl("icons/caches.svg"); sourceSize: Qt.size(27 * root.k, 27 * root.k) }
      SText { s: root.s; px: 22.5; x: 88 * root.s; baselineY: 637.5 - 571; color: "#e3e4e7"
        text: "Caches are using " + root.fmt(root.dset.sizes[7]) + ". Apps rebuild them when they need them." }
    }
    // trash
    Item { opacity: root.v ? root.v.mt : 0; visible: opacity > 0.004
      Image { x: 46 * root.s; y: 45 * root.s; width: 27 * root.s; height: 27 * root.s; source: Qt.resolvedUrl("icons/trash.svg"); sourceSize: Qt.size(27 * root.k, 27 * root.k) }
      SText { s: root.s; px: 22.3; x: 88 * root.s; baselineY: 637.5 - 571; color: "#e3e4e7"
        text: "The Trash is holding " + root.fmt(root.dset.sizes[8]) + " of things you've already deleted." }
    }
    // done
    Item { opacity: root.v ? root.v.md : 0; visible: opacity > 0.004
      Image { x: 43 * root.s; y: 43 * root.s; width: 31 * root.s; height: 31 * root.s; source: Qt.resolvedUrl("icons/check.svg"); sourceSize: Qt.size(31 * root.k, 31 * root.k) }
      SText { s: root.s; px: 22.6; x: 90 * root.s; baselineY: 637.5 - 571; color: "#e3e4e7"; text: "Nothing else is worth clearing right now." }
    }
    // buttons
    component Btn: Item {
      id: btn
      property string label: ""
      property real o: 0
      property bool live: false
      signal clicked()
      property alias hovered: ma.containsMouse
      x: 944 * root.s; y: 30 * root.s; width: 187 * root.s; height: 59 * root.s
      opacity: o; visible: o > 0.004
      scale: ma.pressed && live ? 0.97 : 1
      Behavior on scale { NumberAnimation { duration: 100 } }
      Rectangle { anchors.fill: parent; radius: 15 * root.s; antialiasing: true
        color: btn.live && ma.containsMouse ? "#34353a" : "#26272a"
        Behavior on color { ColorAnimation { duration: 150 } } }
      SText { s: root.s; px: 22.6; weight: Font.Medium; spacing: -0.1; baselineY: 639 - 571 - 30
        x: (btn.width - adv) / 2; color: "#fff"; text: btn.label }
      MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: btn.live
        cursorShape: btn.live ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: btn.clicked() }
    }
    Btn { label: "Clear caches"; o: root.v ? root.v.bc : 0; live: root.stage === "idle1"
      onHoveredChanged: root.hoverBtn = hovered && live ? "caches" : (root.hoverBtn === "caches" ? "" : root.hoverBtn)
      onClicked: { root.hoverBtn = ""; if (root.model && root.mode === "real") root.model.clearCaches(); root.setStage("clear") } }
    Btn { label: "Empty Trash"; o: root.v ? root.v.bt : 0; live: root.stage === "idle2"
      onHoveredChanged: root.hoverBtn = hovered && live ? "trash" : (root.hoverBtn === "trash" ? "" : root.hoverBtn)
      onClicked: { root.hoverBtn = ""; if (root.model && root.mode === "real") root.model.emptyTrash(); root.setStage("trash") } }
  }

  // ---- the drain's dust, over everything ----
  DitherParticles {
    id: parts
    enabled: root.dbgParts
    s: root.s
    rate: L.P.pRate; alpha: L.P.pAlpha
    x: (L.BAR_X + xStart - categoryWidth) * root.s; y: (L.BAR_Y + boxTop) * root.s
  }
}
