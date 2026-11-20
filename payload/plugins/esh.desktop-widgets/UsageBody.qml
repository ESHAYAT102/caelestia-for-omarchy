import QtQuick

// Big weekly percentage, a session bar and when the week resets.
Item {
  id: body
  property var usage: null
  property string fontFamily: ""
  property string reset: ""
  anchors.fill: parent

  function pct(index) {
    var l = usage && usage.limits ? usage.limits[index] : null
    return l ? Math.max(0, Math.min(1, Number(l.percent) || 0)) : -1
  }
  readonly property real session: pct(0)
  readonly property real week: pct(1)

  Text {
    anchors { left: parent.left; top: parent.top }
    textFormat: Text.PlainText
    text: body.session >= 0 ? "5h " + Math.round(body.session * 100) + "%" : ""
    color: Qt.rgba(1, 1, 1, 0.6); font.family: body.fontFamily; font.pixelSize: 11
  }
  Column {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    spacing: 3
    Text {
      textFormat: Text.PlainText
      text: body.week >= 0 ? Math.round(body.week * 100) + "%" : "–"
      color: Qt.rgba(1, 1, 1, 0.94); font.family: body.fontFamily; font.pixelSize: 32; font.weight: Font.DemiBold
    }
    Rectangle {
      width: parent.width; height: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, 0.14)
      Rectangle {
        width: parent.width * Math.max(0, body.week); height: parent.height; radius: 2.5
        color: body.week > 0.85 ? "#ff5d5d" : body.week > 0.6 ? "#ffb347" : "#5ad17a"
      }
    }
    Text {
      textFormat: Text.PlainText
      text: body.reset !== "" ? body.reset : "weekly"
      color: Qt.rgba(1, 1, 1, 0.6); font.family: body.fontFamily; font.pixelSize: 10
    }
  }
}
