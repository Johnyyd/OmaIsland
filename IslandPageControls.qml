import QtQuick
import qs.Commons
import qs.Ui as Ui
import "ui"
import Quickshell
Item { id: islandPart; property var island: null; property var root: island; property var strings: root?root.stringsObj:null; property date clockDate: root?root.clockDate:new Date; Column {
    x: 16; y: 14; width: parent.width-32; spacing: 6; opacity: root.card1?1:0; visible: opacity>0; Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
    SliderRow { glyph: root.volGlyph(); label: "Output"; value: Math.max(0,root.vol); readout: root.muted?"Muted":Math.round(Math.max(0,root.vol)*100)+"%"; dimmed: root.muted; chevron: root.hasBarEntry("omarchy.audio")
      tip: "Open audio panel"; panelId: "omarchy.audio"; onMoved: function(v){if(root.sink&&root.sink.audio)root.sink.audio.volume=v}; onMute: root.toggleMute() }
    SliderRow { visible: root.source!==null; height: visible?30:0; glyph: root.micMuted?"󰍭":"󰍬"; label: "Microphone"; value: Math.max(0,root.micVol); readout: root.micMuted?"Muted":Math.round(Math.max(0,root.micVol)*100)+"%"
      dimmed: root.micMuted; chevron: root.hasBarEntry("omarchy.audio"); tip: "Open audio panel"; panelId: "omarchy.audio"; onMoved: function(v){if(root.source&&root.source.audio)root.source.audio.volume=v}; onMute: root.toggleMicMute() }
    SliderRow { visible: root.brightnessAvailable; height: visible?30:0; glyph: "󰃠"; label: "Display"; value: Math.max(0,root.brightVal); readout: Math.round(Math.max(0,root.brightVal)*100)+"%"; stepSize: .01; live: false
      chevron: root.hasBarEntry("omarchy.monitor"); tip: "Open display panel"; panelId: "omarchy.monitor"; onReleased: function(v){Quickshell.execDetached(["omarchy-brightness-display","--no-osd",Math.round(v*100)+"%"])} }
    Row { spacing: 8; visible: root.footerPanels.length>0; Repeater { model: root.footerPanels; delegate: RoundChip { required property var modelData; box: 26; glyph: modelData.glyph; tip: modelData.label+" panel"
          onHit: root.openPanel(modelData.id) } } }
    Flow { width: parent.width; spacing: 8; visible: root.barWidgets.length>0; height: visible?implicitHeight:0; Repeater { model: root.barWidgets; delegate: RoundChip {
          required property var modelData; box: 26; glyph: modelData.glyph; tip: modelData.label+(modelData.category!==""?" · "+modelData.category:""); onHit: root.openPanel(modelData.id) } } }
    Item { visible: root.trayRowVisible; width: parent.width; height: visible?28:0; T { id: trayCaption; anchors.verticalCenter: parent.verticalCenter; text: "Apps"; font.pixelSize: 10 }
      Row { anchors { left: trayCaption.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 6; Repeater { model: root.trayVisibleItems; delegate: Rectangle { required property var modelData; width: 28; height: 28; radius: 8; color: trayChip.containsMouse?root.chip:"transparent"; Behavior on color {
              ColorAnimation { duration: Style.duration(80) } }
            TrayGlyph { anchors.centerIn: parent; width: 17; height: 17; icon: modelData.icon }
            MouseArea { id: trayChip; anchors.fill: parent; acceptedButtons: Qt.LeftButton|Qt.RightButton|Qt.MiddleButton; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: root.showTip(root.trayLabel(modelData),parent)
              onExited: root.hideTip(parent); onPressed: function(mouse){if(mouse.button===Qt.RightButton){root.openTrayMenu(modelData);mouse.accepted=true}}
              onClicked: function(mouse){if(mouse.button===Qt.RightButton)mouse.accepted=true;else root.pressTrayItem(modelData,mouse.button)} } } }
        Rectangle { visible: root.trayOverflow>0; width: 28; height: 28; radius: 8; color: overflowMouse.containsMouse?root.chip:"transparent"; T { anchors.centerIn: parent; text: "+"+root.trayOverflow; font.pixelSize: 10 }
          MouseArea { id: overflowMouse; anchors.fill: parent; hoverEnabled: true; onEntered: root.showTip("More tray apps in the bar",parent); onExited: root.hideTip(parent) } } } } } }
