import QtQuick
import qs.Ui as Ui

Item {
  id: sliderRow
  required property Item host
  property string glyph: ""
  property string label: ""
  property real value: 0
  property string readout: ""
  property bool dimmed: false
  property string tip: ""
  property bool chevron: false
  property string panelId: ""
  property bool live: true
  property real stepSize: 0.05
  property real minimum: 0
  property real maximum: 1
  property bool integer: false
  signal moved(real v)
  signal released(real v)
  signal mute()
  width: parent ? parent.width : 0
  height: 30
  // Keep the label/slider/readout proportional to the row width so longer
  // values and narrower cards never collide.
  readonly property real labelWidth: Math.max(56, Math.min(108, Math.round(width * 0.25)))
  readonly property real readoutWidth: 48
  readonly property real readoutInset: chevron ? 30 : 8
  readonly property real sliderX: 38 + labelWidth
  readonly property real sliderWidth: Math.max(36,
    width - sliderX - readoutInset - readoutWidth - 8)
  // Hovering the row (anywhere on it) and scrolling nudges the slider.
  // The track itself has its own wheel handling in Ui.PanelSlider.
  function nudge(dir) {
    var s = panelSlider
    var next = Math.max(s.minimum, Math.min(s.maximum, s.liveValue + dir * s.step))
    if (s.integer) next = Math.round(next)
    s.liveValue = next
    if (sliderRow.live) sliderRow.moved(next)
    else sliderRow.released(next)
  }
  G { host: sliderRow.host;
    x: 0; width: 22
    anchors.verticalCenter: parent.verticalCenter
    text: sliderRow.glyph
    color: sliderRow.dimmed ? host.dim : host.fg
    font.pixelSize: 15
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sliderRow.mute()
    }
  }
  T { host: sliderRow.host; x: 30; width: sliderRow.labelWidth; anchors.verticalCenter: parent.verticalCenter; text: sliderRow.label; elide: Text.ElideRight; color: host.fg }
  Ui.PanelSlider {
    id: panelSlider
    x: sliderRow.sliderX; width: sliderRow.sliderWidth
    anchors.verticalCenter: parent.verticalCenter
    value: Math.max(0, sliderRow.value)
    minimum: sliderRow.minimum
    maximum: sliderRow.maximum
    step: sliderRow.stepSize
    integer: sliderRow.integer
    fillColor: host.fg; knobColor: host.fg; trackColor: host.chip
    onMoved: function(v) { if (sliderRow.live) sliderRow.moved(v) }
    onReleased: function(v) { if (!sliderRow.live) sliderRow.released(v) }
    onRightClicked: sliderRow.mute()
  }
  T { host: sliderRow.host;
    width: sliderRow.readoutWidth; horizontalAlignment: Text.AlignRight
    elide: Text.ElideRight; maximumLineCount: 1
    anchors { right: parent.right; rightMargin: sliderRow.readoutInset; verticalCenter: parent.verticalCenter }
    text: sliderRow.readout
    color: sliderRow.dimmed ? host.dim : host.fg
  }
  IconBtn { host: sliderRow.host;
    visible: sliderRow.chevron
    box: 24
    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    glyph: "󰅂"
    tip: sliderRow.tip
    onHit: host.openPanel(sliderRow.panelId)
  }
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    orientation: Qt.Vertical
    onWheel: function(event) {
      var dy = event.angleDelta.y
      if (dy === 0) return
      event.accepted = true
      sliderRow.nudge(dy > 0 ? 1 : -1)
    }
  }
}
