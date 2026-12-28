import QtQuick
import qs.Commons

Rectangle {
  id: btn
  required property Item host
  property string glyph: ""
  property string tip: ""
  property color ink: host.fg
  property int box: 24
  signal hit()
  width: box; height: box; radius: box / 2
  color: area.containsMouse || area.pressed ? host.chip : "transparent"
  Behavior on color { ColorAnimation { duration: Style.duration(80) } }
  scale: area.pressed ? 0.92 : 1
  Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
  G { host: btn.host; anchors.centerIn: parent; text: btn.glyph; color: btn.ink; font.pixelSize: Math.round(btn.box * 0.55) }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (btn.tip) host.showTip(btn.tip, btn)
    onExited: if (btn.tip) host.hideTip(btn)
    onClicked: btn.hit()
  }
}
