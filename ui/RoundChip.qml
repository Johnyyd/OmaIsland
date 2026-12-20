import QtQuick
import qs.Commons
import "."
Rectangle { id: chipItem; property string glyph: ""; property string tip: ""; property color ink: Theme.fg; property bool active: false; property color activeFill: Theme.chip; property int box: 24
  property int glyphSize: Math.round(box*.55); signal hit; width: box; height: box; radius: box/2; color: active?activeFill:area.containsMouse?Theme.chip:"transparent"; scale: area.pressed?.92:1; Behavior on scale {
    NumberAnimation { duration: Style.duration(80) } }
  G { anchors.centerIn: parent; text: chipItem.glyph; color: chipItem.ink; font.pixelSize: chipItem.glyphSize }
  MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: { if(chipItem.tip&&App.root)App.root.showTip(chipItem.tip,chipItem) }
    onExited: { if(chipItem.tip&&App.root)App.root.hideTip(chipItem) }
    onClicked: chipItem.hit() } }
