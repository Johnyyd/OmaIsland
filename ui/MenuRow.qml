import QtQuick
import "."
Rectangle { id: menuRow; required property var rowData; property string glyph: ""; property string name: ""; property string detail: ""; property bool connected: false; signal activated; signal menu; width: parent?parent.width:0; height: 25
  radius: 6; color: rowMouse.containsMouse?Theme.chip:menuRow.connected?Qt.rgba(Theme.fg.r,Theme.fg.g,Theme.fg.b,.06):"transparent"; G { x: 6; width: 18; anchors.verticalCenter: parent.verticalCenter; text: menuRow.glyph
    color: menuRow.connected?Theme.fg:Theme.dim }
  T { x: 30; width: menuRow.width-128; anchors.verticalCenter: parent.verticalCenter; text: menuRow.name; elide: Text.ElideRight; color: menuRow.connected?Theme.fg:Theme.dim; font.pixelSize: 11 }
  T { anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
    text: menuRow.detail; font.pixelSize: 9 }
  MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton|Qt.RightButton; onClicked: function(mouse){if(mouse.button===Qt.RightButton)menuRow.menu();else menuRow.activated()} }
  IconBtn { box: 20; anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
    glyph: "⋯"; ink: Theme.dim; onHit: menuRow.menu() } }
