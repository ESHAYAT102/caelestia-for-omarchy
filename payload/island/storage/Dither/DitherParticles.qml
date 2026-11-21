import QtQuick

// The drain's pixel dust (particles.frag): procedural, driven by one time uniform, drawn only while a
// drain is on. `rect` is the area it covers in the bar's design units.
ShaderEffect {
  id: root
  property real s: 1
  property real time: 0
  property real kind: 0          // 1 caches, 2 trash
  property real t0: 0
  property real t1: 0
  property real xStart: 0        // where the front starts (bar units)
  property real freedPx: 0       // how far it travels
  property real rate: 220
  property real alpha: 0.9
  property real spread: 110
  property real bias: 0.62

  // The dust lives on a 1.8-unit grid (its squares are 3.6 / 5.4 / 7.2 and snap to 3.6), so it is evaluated
  // into a tiny layer texture, one texel per 1.8 units, and shown with nearest filtering: a fifth of the
  // pixels of full resolution, and exactly the same picture.
  readonly property real texel: 1.8
  readonly property real boxTop: -250
  readonly property real boxH: 430
  // a fixed size (so the layer texture is made once) unless a drain is longer than it can hold
  readonly property real boxW: Math.max(420, freedPx + 190)
  readonly property real leftOfStart: boxW - 80      // item's left edge, left of xStart
  width: boxW * s
  height: boxH * s
  // drawn once, invisibly, at start so the pipeline is built before the first drain, not during it
  property bool warm: true
  Timer { interval: 400; running: root.warm; onTriggered: root.warm = false }
  opacity: warm ? 0.0 : 1.0
  visible: warm || (kind > 0 && time >= t0 && time < t1 + 1.0)
  blending: true
  layer.enabled: true
  layer.smooth: false
  layer.textureSize: Qt.size(Math.ceil(boxW / texel), Math.ceil(boxH / texel))

  property vector2d itemSize: Qt.vector2d(Math.ceil(boxW / texel) * texel, Math.ceil(boxH / texel) * texel)
  property vector2d origin: Qt.vector2d(leftOfStart - xStart, -boxTop)
  property vector4d k0: Qt.vector4d(t0, t1, xStart, freedPx)
  property vector4d k1: Qt.vector4d(kind, rate, alpha, time)
  property vector4d k2: Qt.vector4d(spread, bias, 160, 0)

  fragmentShader: Qt.resolvedUrl("particles.frag.qsb")
}
