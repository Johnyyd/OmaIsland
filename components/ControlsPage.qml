import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Column {
  id: controlsPageRoot
  required property Item host
  required property var strings
  x: 16; y: 14; width: parent.width - 32
  spacing: 6
  opacity: view.card1 ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

  SliderRow { host: controlsPageRoot.host;
    glyph: host.volGlyph()
    label: "Output"
    value: Math.max(0, host.vol)
    readout: host.muted ? "Muted" : Math.round(Math.max(0, host.vol) * 100) + "%"
    dimmed: host.muted
    chevron: host.hasBarEntry("omarchy.audio")
    tip: "Open audio panel"
    panelId: "omarchy.audio"
    onMoved: function(v) { if (host.sink && host.sink.audio) host.sink.audio.volume = v }
    onMute: host.toggleMute()
  }

  Column {
    visible: host.audioSinks.length > 0
    width: parent.width
    spacing: 2
    Repeater {
      model: host.audioSinks
      delegate: Item {
        required property var modelData
        readonly property bool isDefault: Pipewire.defaultAudioSink !== null
          && Pipewire.defaultAudioSink.id === modelData.id
        width: parent.width; height: 24
        Rectangle {
          anchors.fill: parent
          radius: 6
          color: sinkRowMouse.containsMouse ? host.chip : "transparent"
        }
        G { host: controlsPageRoot.host;
          x: 2; width: 18
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: isDefault ? "󰄬" : ""
          color: host.fg; font.pixelSize: 11
        }
        G { host: controlsPageRoot.host;
          x: 22; width: 18
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: "󰕾"
          color: isDefault ? host.fg : host.dim
          font.pixelSize: 13
        }
        T { host: controlsPageRoot.host;
          x: 44; width: parent.width - 44 - 52
          anchors.verticalCenter: parent.verticalCenter
          text: String(modelData.description || modelData.nickname || modelData.name || "")
          elide: Text.ElideRight
          color: isDefault ? host.fg : host.dim
        }
        T { host: controlsPageRoot.host;
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          text: modelData.audio && modelData.audio.muted ? "Muted"
            : (modelData.audio ? Math.round(modelData.audio.volume * 100) + "%" : "")
          color: host.dim; font.pixelSize: 10
        }
        MouseArea {
          id: sinkRowMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAudioSink(modelData)
        }
      }
    }
  }

  // Per-app mixer: playing and recording streams with a mute toggle
  // and volume slider each. Capped at four rows; the rest open the
  // audio panel.
  Column {
    visible: host.audioStreams.length > 0
    width: parent.width
    spacing: 2
    Item {
      width: parent.width; height: 16
      T { host: controlsPageRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: "Applications"
        color: host.dim
        font.pixelSize: 10
      }
    }
    Repeater {
      model: host.audioStreamRows
      delegate: Item {
        id: streamRow
        required property var modelData
        readonly property var audio: modelData.node ? modelData.node.audio : null
        readonly property bool muted: audio ? audio.muted : false
        width: parent.width; height: 30
        G { host: controlsPageRoot.host;
          x: 0; width: 22
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.isInput ? (streamRow.muted ? "󰍭" : "󰍬")
            : (streamRow.muted ? "󰝟" : "󰕾")
          color: streamRow.muted ? host.dim : host.fg
          font.pixelSize: 15
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: if (streamRow.audio) streamRow.audio.muted = !streamRow.audio.muted
          }
        }
        Item {
          x: 26; width: 16; height: 16
          anchors.verticalCenter: parent.verticalCenter
          Image {
            id: streamIconImg
            anchors.fill: parent
            source: String(modelData.icon || "")
            sourceSize: Qt.size(32, 32)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: status === Image.Ready && String(source || "").length > 0
          }
          G { host: controlsPageRoot.host;
            anchors.centerIn: parent
            visible: !streamIconImg.visible
            text: "󰀻"
            color: host.dim
            font.pixelSize: 12
          }
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: host.showTip("Open " + streamRow.modelData.app, parent)
            onExited: host.hideTip(parent)
            onClicked: host.activateAudioStream(streamRow.modelData)
          }
        }
        T { host: controlsPageRoot.host;
          x: 46; width: 100
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.app
          elide: Text.ElideRight
          color: streamRow.muted ? host.dim : host.fg
        }
        Ui.PanelSlider {
          x: 150; width: streamRow.width - 196
          anchors.verticalCenter: parent.verticalCenter
          value: streamRow.audio ? Math.max(0, streamRow.audio.volume) : 0
          step: 0.05
          fillColor: host.fg; knobColor: host.fg; trackColor: host.chip
          onMoved: function(v) { if (streamRow.audio) streamRow.audio.volume = v }
          onRightClicked: if (streamRow.audio) streamRow.audio.muted = !streamRow.audio.muted
        }
        T { host: controlsPageRoot.host;
          width: 42; horizontalAlignment: Text.AlignRight
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          text: streamRow.muted ? "Muted"
            : Math.round((streamRow.audio ? Math.max(0, streamRow.audio.volume) : 0) * 100) + "%"
          color: streamRow.muted ? host.dim : host.fg
          font.pixelSize: 10
        }
      }
    }
    Item {
      visible: host.audioStreamExtra > 0
      width: parent.width; height: 20
      T { host: controlsPageRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: "+" + host.audioStreamExtra + " more applications"
        color: host.dim
        font.pixelSize: 10
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.openPanel("omarchy.audio")
      }
    }
  }

  SliderRow { host: controlsPageRoot.host;
    visible: host.source !== null
    height: visible ? 30 : 0
    glyph: host.micMuted ? "󰍭" : "󰍬"
    label: "Microphone"
    value: Math.max(0, host.micVol)
    readout: host.micMuted ? "Muted" : Math.round(Math.max(0, host.micVol) * 100) + "%"
    dimmed: host.micMuted
    chevron: host.hasBarEntry("omarchy.audio")
    tip: "Open audio panel"
    panelId: "omarchy.audio"
    onMoved: function(v) { if (host.source && host.source.audio) host.source.audio.volume = v }
    onMute: host.toggleMicMute()
  }

  Column {
    visible: host.audioSources.length > 0
    width: parent.width
    spacing: 2
    Repeater {
      model: host.audioSources
      delegate: Item {
        required property var modelData
        readonly property bool isDefault: Pipewire.defaultAudioSource !== null
          && Pipewire.defaultAudioSource.id === modelData.id
        width: parent.width; height: 24
        Rectangle {
          anchors.fill: parent
          radius: 6
          color: srcRowMouse.containsMouse ? host.chip : "transparent"
        }
        G { host: controlsPageRoot.host;
          x: 2; width: 18
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: isDefault ? "󰄬" : ""
          color: host.fg; font.pixelSize: 11
        }
        G { host: controlsPageRoot.host;
          x: 22; width: 18
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: "󰍬"
          color: isDefault ? host.fg : host.dim
          font.pixelSize: 13
        }
        T { host: controlsPageRoot.host;
          x: 44; width: parent.width - 44 - 52
          anchors.verticalCenter: parent.verticalCenter
          text: String(modelData.description || modelData.nickname || modelData.name || "")
          elide: Text.ElideRight
          color: isDefault ? host.fg : host.dim
        }
        T { host: controlsPageRoot.host;
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          text: modelData.audio && modelData.audio.muted ? "Muted"
            : (modelData.audio ? Math.round(modelData.audio.volume * 100) + "%" : "")
          color: host.dim; font.pixelSize: 10
        }
        MouseArea {
          id: srcRowMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: host.setAudioSource(modelData)
        }
      }
    }
  }

  SliderRow { host: controlsPageRoot.host;
    visible: host.brightnessAvailable
    height: visible ? 30 : 0
    glyph: "󰃠"
    label: "Display"
    value: Math.max(0, host.brightVal)
    readout: Math.round(Math.max(0, host.brightVal) * 100) + "%"
    stepSize: 0.01
    live: false
    chevron: host.hasBarEntry("omarchy.monitor")
    tip: "Open display panel"
    panelId: "omarchy.monitor"
    onReleased: function(v) { Quickshell.execDetached(["omarchy-brightness-display", "--no-osd", Math.round(v * 100) + "%"]) }
  }

  Row {
    spacing: 8
    visible: host.footerPanels.length > 0
    Repeater {
      model: host.footerPanels
      delegate: Item {
        required property var modelData
        readonly property bool isPower: modelData.id === "omarchy.power"
        width: isPower && host.batteryPresent ? 26 + 8 + powerText.implicitWidth : 26
        height: 26
        RoundChip { host: controlsPageRoot.host;
          id: powerChip
          box: 26
          glyph: isPower && host.batteryPresent ? host.batteryGlyph : modelData.glyph
          tip: modelData.label + " panel"
          onHit: host.openPanel(modelData.id)
        }
        T { host: controlsPageRoot.host;
          id: powerText
          visible: isPower && host.batteryPresent
          anchors { left: powerChip.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
          text: strings.t("battery.title") + " " + Math.round(host.batteryFraction * 100) + "%"
          color: host.fg
          font.pixelSize: 11
        }
      }
    }
  }

  // Other bar widgets. These are discovered from the live bar layout,
  // so a third-party plugin gets a chip without the Island knowing
  // about it in advance. Wrapping keeps a crowded bar inside the card.
  Item {
    visible: host.barWidgets.length > 0
    width: parent.width
    height: visible ? pluginsFlow.implicitHeight : 0
    T { host: controlsPageRoot.host;
      id: pluginsCaption
      anchors.verticalCenter: parent.verticalCenter
      text: "Plugins"
      font.pixelSize: 10
    }
    Flow {
      id: pluginsFlow
      anchors { left: pluginsCaption.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
      spacing: 8
      Repeater {
        model: host.barWidgets
        delegate: RoundChip { host: controlsPageRoot.host;
          required property var modelData
          box: 26
          glyph: modelData.glyph
          tip: modelData.label + (modelData.category !== "" ? " · " + modelData.category : "")
          onHit: host.openPanel(modelData.id)
        }
      }
    }
  }

  // Running apps and tray-only apps: one chip per app. Left click focuses
  // a running window (or runs a tray item's primary action); right click
  // opens the app's tray menu when it has one.
  Item {
    visible: host.trayRowVisible
    width: parent.width; height: visible ? 28 : 0
    T { host: controlsPageRoot.host; id: trayCaption; anchors.verticalCenter: parent.verticalCenter; text: "Apps"; font.pixelSize: 10 }
    Row {
      anchors { left: trayCaption.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
      spacing: 6
      Repeater {
        model: host.trayVisibleItems
        delegate: Rectangle {
          required property var modelData
          width: 28; height: 28; radius: 8
          color: trayChip.containsMouse ? host.chip : "transparent"
          Behavior on color { ColorAnimation { duration: Style.duration(80) } }
          TrayGlyph { host: controlsPageRoot.host;
            id: appRowGlyph
            visible: String(modelData.icon || "").length > 0
            anchors.centerIn: parent; width: 17; height: 17; icon: modelData.icon
          }
          G { host: controlsPageRoot.host;
            visible: !appRowGlyph.visible
            anchors.centerIn: parent
            text: modelData.glyph || "󰀻"
            font.pixelSize: 15
          }
          MouseArea {
            id: trayChip
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: host.showTip(host.appRowTip(modelData), parent)
            onExited: host.hideTip(parent)
            onPressed: function(mouse) {
              if (mouse.button !== Qt.RightButton) return
              if (modelData.kind === "app") host.openWindowMenu(modelData)
              else if (modelData.trayItem) host.openTrayMenu(modelData.trayItem)
              else return
              mouse.accepted = true
            }
            onClicked: function(mouse) {
              if (mouse.button === Qt.RightButton) { mouse.accepted = true; return }
              if (modelData.kind === "app") {
                if (mouse.button === Qt.LeftButton) host.activateRunningApp(modelData)
                else if (mouse.button === Qt.MiddleButton) host.closeRunningApp(modelData)
              } else {
                host.pressTrayItem(modelData.trayItem, mouse.button)
              }
            }
          }
        }
      }
      Rectangle {
        visible: host.trayOverflow > 0
        width: 28; height: 28; radius: 8
        color: overflowMouse.containsMouse ? host.chip : "transparent"
        T { host: controlsPageRoot.host; anchors.centerIn: parent; text: "+" + host.trayOverflow; font.pixelSize: 10 }
        MouseArea {
          id: overflowMouse
          anchors.fill: parent; hoverEnabled: true
          onEntered: host.showTip("More apps", parent)
          onExited: host.hideTip(parent)
        }
      }
    }
  }
}
