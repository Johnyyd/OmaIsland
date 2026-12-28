import QtQuick
import qs.Commons

Rectangle {
  id: chipItem
  required property Item host
  property string glyph: ""
  property string tip: ""
  property color ink: host.fg
  property bool active: false
  property color activeFill: host.chip
  property int box: 24
  property int glyphSize: Math.round(box * 0.55)
  signal hit()
  width: box; height: box; radius: box / 2
  color: active ? activeFill : (area.containsMouse ? host.chip : "transparent")
  Behavior on color { ColorAnimation { duration: Style.duration(80) } }
  scale: area.pressed ? 0.92 : 1
  Behavior on scale { NumberAnimation { duration: Style.duration(80) } }
  G { host: chipItem.host; anchors.centerIn: parent; text: chipItem.glyph; color: chipItem.ink; font.pixelSize: chipItem.glyphSize }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (chipItem.tip) host.showTip(chipItem.tip, chipItem)
    onExited: if (chipItem.tip) host.hideTip(chipItem)
    onClicked: chipItem.hit()
  }
}
