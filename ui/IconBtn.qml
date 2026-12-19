import QtQuick
import "."
Rectangle { id: btn; property string glyph: ""; property string tip: ""; property color ink: Theme.fg; property int box: 24; signal hit; width: box; height: box; radius: box/2
  color: area.containsMouse||area.pressed?Theme.chip:"transparent"; G { anchors.centerIn: parent; text: btn.glyph; color: btn.ink; font.pixelSize: Math.round(btn.box*.55) }
  MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: { if(btn.tip&&App.root)App.root.showTip(btn.tip,btn) }
    onExited: { if(btn.tip&&App.root)App.root.hideTip(btn) }
    onClicked: btn.hit() } }
