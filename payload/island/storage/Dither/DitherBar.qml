import QtQuick

// The dithered bar, drawn by one fragment shader (dither.frag): ordered Bayer 8x8 threshold against a
// per-row tone, 7.2 px cells with 5.6 px lit squares, per-segment hover/dim, rims, separators, caps,
// scan head and glows. QML only sets uniforms; nothing here loops over cells.
//
// `segs`: nine { x0, x1, h (hover 0..1), f (tone factor), c:[r,g,b], ph (bayer phase dx*8+dy, +64 when armed) }
// in the bar's design units (the bar is 1078 x 160). `s` is pixels per design unit.
ShaderEffect {
  id: root
  property real s: 1
  property var segs: []
  property real dim: 0
  property real headAmt: 0
  property real headKind: 0
  property real headX: 0
  property real fillW: 0
  property real dotMul: 1
  // the look; see StorageLogic.P for what each one means
  property var look: ({})

  readonly property real margin: 70      // room around the bar for the glow
  readonly property real barW: 1078
  readonly property real barH: 160
  width: (barW + 2 * margin) * s
  height: (barH + 2 * margin) * s
  blending: true

  property vector2d itemSize: Qt.vector2d(barW + 2 * margin, barH + 2 * margin)
  property vector2d origin: Qt.vector2d(margin, margin)

  function sv(i) { var g = segs[i]; return g ? Qt.vector4d(g.x0, g.x1, g.h, g.f) : Qt.vector4d(0, 0, 0, 1) }
  function cv(i) { var g = segs[i]; return g ? Qt.vector4d(g.c[0] / 255, g.c[1] / 255, g.c[2] / 255, g.ph) : Qt.vector4d(0, 0, 0, 0) }
  property vector4d s0: sv(0)
  property vector4d s1: sv(1)
  property vector4d s2: sv(2)
  property vector4d s3: sv(3)
  property vector4d s4: sv(4)
  property vector4d s5: sv(5)
  property vector4d s6: sv(6)
  property vector4d s7: sv(7)
  property vector4d s8: sv(8)
  property vector4d c0: cv(0)
  property vector4d c1: cv(1)
  property vector4d c2: cv(2)
  property vector4d c3: cv(3)
  property vector4d c4: cv(4)
  property vector4d c5: cv(5)
  property vector4d c6: cv(6)
  property vector4d c7: cv(7)
  property vector4d c8: cv(8)
  property vector4d g0: Qt.vector4d(dim, headAmt, headKind, headX)
  property vector4d g1: Qt.vector4d(fillW, dotMul, look.glowIdle, look.glowHover)
  property vector4d g2: Qt.vector4d(look.glowScan, look.scanShadow, look.headLine, look.wmRange)
  property vector4d g3: Qt.vector4d(look.wmPow, look.headRange, look.headPow, look.bgScale)
  property vector4d g4: Qt.vector4d(look.lit, look.litA, look.dotSize, look.dotA)
  property vector4d g5: Qt.vector4d(look.litDim, look.bgDim, look.rimDim, look.toneDim)
  property real time: 0
  property vector4d g7: Qt.vector4d(time, look.jitter, look.rate, look.sparkle)
  property vector4d g6: Qt.vector4d(look.hoverBg, look.dotDim, look.hoverA, look.hoverB)

  // the per-row tone of each segment (22 rows x 9 segments), sampled with texelFetch
  property variant prof: profileImage
  Image { id: profileImage; source: "profile.png"; visible: false; smooth: false; mipmap: false; cache: true }

  fragmentShader: Qt.resolvedUrl("dither.frag.qsb")
}
