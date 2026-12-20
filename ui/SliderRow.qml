import QtQuick
import qs.Commons
import qs.Ui as Ui
import "."
Item { id: sliderRow; property string glyph: ""; property string label: ""; property real value: 0; property string readout: ""; property bool dimmed: false; property string tip: ""; property bool chevron: false; property string panelId: ""
  property bool live: true; property real stepSize: .05; signal moved(real v); signal released(real v); signal mute; width: parent?parent.width:0; height: 30; G { x: 0; width: 22; anchors.verticalCenter: parent.verticalCenter
    text: sliderRow.glyph; color: sliderRow.dimmed?Theme.dim:Theme.fg; font.pixelSize: 15; MouseArea { anchors.fill: parent; onClicked: sliderRow.mute() } }
  T { x: 30; width: 108; anchors.verticalCenter: parent.verticalCenter; text: sliderRow.label; elide: Text.ElideRight; color: Theme.fg }
  Ui.PanelSlider { x: 152; width: sliderRow.width-220; anchors.verticalCenter: parent.verticalCenter; value: Math.max(0,sliderRow.value); step: sliderRow.stepSize; fillColor: Theme.fg; knobColor: Theme.fg; trackColor: Theme.chip
    onMoved: function(v){if(sliderRow.live)sliderRow.moved(v)}; onReleased: function(v){if(!sliderRow.live)sliderRow.released(v)}; onRightClicked: sliderRow.mute() }
  T { width: 40; horizontalAlignment: Text.AlignRight; anchors { right: parent.right; rightMargin: 30; verticalCenter: parent.verticalCenter }
    text: sliderRow.readout; color: sliderRow.dimmed?Theme.dim:Theme.fg }
  IconBtn { visible: sliderRow.chevron; box: 24; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    glyph: "󰅂"; tip: sliderRow.tip; onHit: { if(App.root)App.root.openPanel(sliderRow.panelId) } } }
