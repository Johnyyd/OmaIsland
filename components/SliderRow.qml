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
    MouseArea { anchors.fill: parent; onClicked: sliderRow.mute() }
  }
  T { host: sliderRow.host; x: 30; width: 108; anchors.verticalCenter: parent.verticalCenter; text: sliderRow.label; elide: Text.ElideRight; color: host.fg }
  Ui.PanelSlider {
    id: panelSlider
    x: 152; width: sliderRow.width - 220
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
    width: 40; horizontalAlignment: Text.AlignRight
    anchors { right: parent.right; rightMargin: 30; verticalCenter: parent.verticalCenter }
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
