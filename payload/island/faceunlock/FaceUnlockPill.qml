import QtQuick

// The island grown into a rounded square around the face animation.
Item {
  id: pill
  required property var face
  // Keeps the last state while it fades out.
  property string shown: "scan"
  Component.onCompleted: if (face.phase !== "idle") shown = face.phase
  Connections {
    target: pill.face
    function onPhaseChanged() { if (pill.face.phase !== "idle") pill.shown = pill.face.phase }
  }

  FaceGlyph {
    anchors.centerIn: parent
    width: 62; height: 62
    mode: pill.shown
    opacity: pill.face.pillShown && pill.face.phase !== "idle" ? 1 : 0
    visible: opacity > 0.01
    scale: opacity < 1 ? 0.7 + 0.3 * opacity : 1
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
  }
}
