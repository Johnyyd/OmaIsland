import QtQuick
import qs.Commons

// Shared pill button for option rows: optional leading icon, centered label,
// active fill/outline, press scale and optional tooltip.
Rectangle {
  id: chip
  required property Item host
  property string text: ""
  property string iconSource: ""
  property int iconSize: 14
  property bool active: false
  property color ink: host.fg
  property color activeInk: host.fg
  property color idleLine: Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
  property color activeLine: host.fg
  property color activeFill: host.chip
  property int fontSize: 10
  property bool bold: false
  property string tip: ""
  property int horizontalPadding: 20
  signal hit()

  implicitWidth: content.implicitWidth + horizontalPadding
  implicitHeight: 24
  width: implicitWidth
  height: implicitHeight
  radius: height / 2
  color: active ? activeFill : "transparent"
  border.width: 1
  border.color: active ? activeLine : idleLine
  scale: area.pressed ? 0.95 : 1
  Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
  Behavior on color { ColorAnimation { duration: Style.duration(80) } }

  Row {
    id: content
    anchors.centerIn: parent
    spacing: chip.iconSource !== "" ? 4 : 0
    Image {
      width: chip.iconSource !== "" ? chip.iconSize : 0
      height: width
      anchors.verticalCenter: parent.verticalCenter
      source: chip.iconSource
      sourceSize: Qt.size(chip.iconSize * 2, chip.iconSize * 2)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      visible: chip.iconSource !== ""
    }
    T { host: chip.host;
      anchors.verticalCenter: parent.verticalCenter
      text: chip.text
      color: chip.active ? chip.activeInk : chip.ink
      font.pixelSize: chip.fontSize
      font.bold: chip.bold
    }
  }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (chip.tip) chip.host.showTip(chip.tip, chip)
    onExited: if (chip.tip) chip.host.hideTip(chip)
    onClicked: chip.hit()
  }
}
