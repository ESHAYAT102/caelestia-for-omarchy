import QtQuick
import qs.Commons

// One glass tile: a dark frosted card with a small caption top right.
Rectangle {
  id: tile
  property string caption: ""
  property int cols: 1
  property int rows: 1
  readonly property int unit: 118
  readonly property int gap: 10
  default property alias content: body.data

  width: unit * cols + gap * (cols - 1)
  height: unit * rows + gap * (rows - 1)
  radius: 24
  color: Qt.rgba(0.05, 0.06, 0.09, 0.74)
  border.width: 1
  border.color: Qt.rgba(1, 1, 1, 0.09)

  Text {
    visible: tile.caption !== ""
    anchors { top: parent.top; right: parent.right; topMargin: 12; rightMargin: 14 }
    textFormat: Text.PlainText
    text: tile.caption
    color: Qt.rgba(1, 1, 1, 0.62)
    font.family: Style.font.family
    font.pixelSize: 10
    font.weight: Font.DemiBold
  }
  Item { id: body; anchors.fill: parent; anchors.margins: 14 }
}
