import QtQuick
import QtQuick.Shapes

// The face-unlock animation, drawn in a 100x100 box scaled to the item.
// mode "scan": a line-drawn face looking around inside four breathing corner
// brackets; "ok": the brackets give way to a ring and a tick; "fail": it
// turns red, frowns and shakes its head.
Item {
  id: glyph
  property string mode: "idle"
  property color ink: "#ffffff"
  property color good: "#30d158"
  property color bad: "#ff453a"
  implicitWidth: 100
  implicitHeight: 100

  property real phase: 0     // the scan's loop, 0..1
  property real done: 0      // 0 = face, 1 = brackets gone
  property real ring: 0      // the ring drawing round
  property real tick: 0      // the tick drawing
  property real frown: 0     // 0 = smile, 1 = frown
  property real shake: 0
  readonly property color line: mode === "fail" ? bad : mode === "ok" ? good : ink
  Behavior on frown { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

  // Looking round: the nose travels furthest, so the head seems to turn.
  readonly property real turn: mode === "scan" ? Math.sin(phase * 2 * Math.PI) : 0
  readonly property real nod: mode === "scan" ? Math.sin(phase * 4 * Math.PI) : 0
  readonly property real breathe: mode === "scan" ? 1 - 0.05 * (0.5 - 0.5 * Math.cos(phase * 4 * Math.PI)) : 1

  NumberAnimation on phase {
    running: glyph.mode === "scan" && glyph.visible
    from: 0; to: 1; duration: 1600; loops: Animation.Infinite
  }
  onModeChanged: {
    okAnim.stop(); failAnim.stop()
    done = 0; ring = 0; tick = 0; shake = 0
    frown = mode === "fail" ? 1 : 0
    if (mode === "ok") okAnim.start()
    else if (mode === "fail") failAnim.start()
  }
  SequentialAnimation {
    id: okAnim
    ParallelAnimation {
      NumberAnimation { target: glyph; property: "done"; from: 0; to: 1; duration: 180; easing.type: Easing.InCubic }
      NumberAnimation { target: glyph; property: "ring"; from: 0; to: 1; duration: 340; easing.type: Easing.InOutCubic }
      SequentialAnimation {
        PauseAnimation { duration: 200 }
        NumberAnimation { target: glyph; property: "tick"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
      }
    }
  }
  SequentialAnimation {
    id: failAnim
    NumberAnimation { target: glyph; property: "shake"; from: 0; to: -9; duration: 60 }
    NumberAnimation { target: glyph; property: "shake"; to: 8; duration: 90 }
    NumberAnimation { target: glyph; property: "shake"; to: -6; duration: 80 }
    NumberAnimation { target: glyph; property: "shake"; to: 3; duration: 70 }
    NumberAnimation { target: glyph; property: "shake"; to: 0; duration: 60 }
  }

  Item {
    width: 100; height: 100
    anchors.centerIn: parent
    scale: Math.min(glyph.width, glyph.height) / 100
    transform: Translate { x: glyph.shake * Math.min(glyph.width, glyph.height) / 100 }

    // Corner brackets.
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      opacity: 1 - glyph.done
      scale: glyph.breathe * (1 - 0.25 * glyph.done)
      ShapePath {
        strokeColor: glyph.line; strokeWidth: 6.5; fillColor: "transparent"
        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
        PathSvg { path: "M 5 28 L 5 22 C 5 11 11 5 22 5 L 28 5 M 72 5 L 78 5 C 89 5 95 11 95 22 L 95 28 M 95 72 L 95 78 C 95 89 89 95 78 95 L 72 95 M 28 95 L 22 95 C 11 95 5 89 5 78 L 5 72" }
      }
    }
    // Eyes, nose and mouth.
    Item {
      anchors.fill: parent
      opacity: 1 - glyph.done
      scale: 1 - 0.3 * glyph.done
      Shape {
        width: 100; height: 100
        x: 6 * glyph.turn; y: 2 * glyph.nod
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeColor: glyph.line; strokeWidth: 6.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
          startX: 31; startY: 34
          PathLine { x: 31; y: 42 }
          PathMove { x: 69; y: 34 }
          PathLine { x: 69; y: 42 }
        }
      }
      Shape {
        width: 100; height: 100
        x: 10 * glyph.turn; y: 2.5 * glyph.nod
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeColor: glyph.line; strokeWidth: 6.5; fillColor: "transparent"
          capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
          PathSvg { path: "M 52 35 L 52 53 Q 52 58 46 58" }
        }
      }
      Shape {
        width: 100; height: 100
        x: 7 * glyph.turn; y: 2 * glyph.nod
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeColor: glyph.line; strokeWidth: 6.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
          startX: 34; startY: 70 + 5 * glyph.frown
          PathQuad { x: 66; y: 70 + 5 * glyph.frown; controlX: 50; controlY: 83 - 24 * glyph.frown }
        }
      }
    }
    // Recognised: ring and tick.
    Shape {
      anchors.fill: parent
      visible: glyph.ring > 0
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: glyph.good; strokeWidth: 6.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
        PathAngleArc { centerX: 50; centerY: 50; radiusX: 44; radiusY: 44; startAngle: -90; sweepAngle: 360 * glyph.ring }
      }
    }
    Shape {
      anchors.fill: parent
      visible: glyph.tick > 0
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        // The short stroke takes the first third, the long one the rest.
        readonly property real a: Math.min(1, glyph.tick * 3)
        readonly property real b: Math.max(0, (glyph.tick * 3 - 1) / 2)
        strokeColor: glyph.good; strokeWidth: 8; fillColor: "transparent"
        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
        startX: 30; startY: 52
        PathLine { x: 30 + 14 * Math.min(1, glyph.tick * 3); y: 52 + 13 * Math.min(1, glyph.tick * 3) }
        PathLine {
          x: 44 + 27 * Math.max(0, (glyph.tick * 3 - 1) / 2) - 14 * (1 - Math.min(1, glyph.tick * 3))
          y: 65 - 28 * Math.max(0, (glyph.tick * 3 - 1) / 2) - 13 * (1 - Math.min(1, glyph.tick * 3))
        }
      }
    }
  }
}
