import QtQuick

Rectangle {
  id: menuRow
  required property Item host
  required property var rowData
  property string glyph: ""
  property string name: ""
  property string detail: ""
  property bool connected: false
  property bool showMenu: true
  signal activated()
  signal menu()
  width: parent ? parent.width : 0
  height: 25
  radius: 6
  color: rowMouse.containsMouse ? host.chip
    : (menuRow.connected ? Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.06) : "transparent")
  G { host: menuRow.host; x: 6; width: 18; anchors.verticalCenter: parent.verticalCenter; text: menuRow.glyph; color: menuRow.connected ? host.fg : host.dim }
  T { host: menuRow.host;
    x: 30; width: menuRow.width - 128
    anchors.verticalCenter: parent.verticalCenter
    text: menuRow.name; elide: Text.ElideRight
    color: menuRow.connected ? host.fg : host.dim
    font.pixelSize: 11
  }
  T { host: menuRow.host;
    anchors { right: parent.right; rightMargin: menuRow.showMenu ? 28 : 14; verticalCenter: parent.verticalCenter }
    text: menuRow.detail
    font.pixelSize: 9
  }
  MouseArea {
    id: rowMouse
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: function(mouse) { if (mouse.button === Qt.RightButton) menuRow.menu(); else menuRow.activated() }
  }
  IconBtn { host: menuRow.host;
    visible: menuRow.showMenu
    box: 20
    anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
    glyph: "⋯"
    ink: host.dim
    onHit: menuRow.menu()
  }
}
