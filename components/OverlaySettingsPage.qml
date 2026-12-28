import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../OverlayModel.js" as OverlayModel

Column {
  id: overlayColumn
  required property Item host
  required property var strings
  opacity: host.settingsFocus === "overlay" ? 1 : 0
  visible: opacity > 0.01
  x: 18; y: 54; width: parent.width - 36
  spacing: 5

  property alias inputText: overlayItemInput.text
  property bool resetArmed: false
  function clearInput() { overlayItemInput.text = "" }
  function scrollToEnd() {
    if (!overlayItemsFlick) return
    overlayItemsFlick.contentX = Math.max(0,
      overlayItemsFlick.contentWidth - overlayItemsFlick.width)
  }
  onVisibleChanged: if (!visible) { resetArmed = false; resetArmTimer.stop() }
  Timer {
    id: resetArmTimer
    interval: 2400
    repeat: false
    onTriggered: overlayColumn.resetArmed = false
  }
  Flow {
    width: parent.width
    spacing: 4
    Repeater {
      model: host.overlayPresetOptions
      delegate: Rectangle {
        required property var modelData
        readonly property bool activePreset: host.overlayConfig.preset === modelData.id
        readonly property bool chosen: activePreset && !host.overlayAuto
        width: presetContent.implicitWidth + 16
        height: 24
        radius: 12
        color: chosen ? host.chip : "transparent"
        border.width: 1
        border.color: chosen ? host.fg
          : (activePreset && host.overlayAuto ? host.accent
            : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55))
        scale: presetMouse.pressed ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Style.duration(80) } }
        Row {
          id: presetContent
          anchors.centerIn: parent
          spacing: 4
          Image {
            width: 14; height: 14
            anchors.verticalCenter: parent.verticalCenter
            source: host.resolveOverlaySource(OverlayModel.presets[modelData.id].items[0])
            sourceSize: Qt.size(28, 28)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
          }
          T { host: overlayColumn.host;
            id: presetLabel
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.label
            color: host.fg; font.pixelSize: 10; font.bold: chosen
          }
        }
        MouseArea {
          id: presetMouse
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.selectOverlayPreset(modelData.id)
        }
      }
    }
  }
  Row {
    width: parent.width
    height: 24
    spacing: 6
    Rectangle {
      width: autoLabel.implicitWidth + 20; height: 24; radius: 12
      color: host.overlayAuto ? host.chip : "transparent"
      border.width: 1
      border.color: host.overlayAuto ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
      scale: autoMouse.pressed ? 0.95 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(80) } }
      T { host: overlayColumn.host;
        id: autoLabel
        anchors.centerIn: parent
        text: strings.t("overlay.auto")
        color: host.fg; font.pixelSize: 10; font.bold: host.overlayAuto
      }
      MouseArea {
        id: autoMouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.setOverlayAuto(!host.overlayAuto)
      }
    }
    Rectangle {
      width: customLabel.implicitWidth + 20; height: 24; radius: 12
      color: host.overlayConfig.preset === "custom" && !host.overlayAuto ? host.chip : "transparent"
      border.width: 1
      border.color: host.overlayConfig.preset === "custom" && !host.overlayAuto
        ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
      scale: customMouse.pressed ? 0.95 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(80) } }
      T { host: overlayColumn.host;
        id: customLabel
        anchors.centerIn: parent
        text: strings.t("overlay.custom")
        color: host.fg; font.pixelSize: 10
        font.bold: host.overlayConfig.preset === "custom" && !host.overlayAuto
      }
      MouseArea {
        id: customMouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.selectOverlayCustom()
      }
    }
    Rectangle {
      width: resetLabel.implicitWidth + 20; height: 24; radius: 12
      color: overlayColumn.resetArmed ? host.chip : "transparent"
      border.width: 1
      border.color: overlayColumn.resetArmed ? host.urgent
        : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
      scale: resetMouse.pressed ? 0.95 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(80) } }
      T { host: overlayColumn.host;
        id: resetLabel
        anchors.centerIn: parent
        text: overlayColumn.resetArmed ? strings.t("overlay.confirmReset") : strings.t("overlay.reset")
        color: overlayColumn.resetArmed ? host.urgent : host.dim; font.pixelSize: 10
      }
      MouseArea {
        id: resetMouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (overlayColumn.resetArmed) {
            overlayColumn.resetArmed = false
            resetArmTimer.stop()
            host.resetOverlay()
          } else {
            overlayColumn.resetArmed = true
            resetArmTimer.restart()
          }
        }
      }
    }
    Item {
      width: parent.width - autoLabel.parent.width - customLabel.parent.width
        - resetLabel.parent.width - 18
      height: 24
      T { host: overlayColumn.host;
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: host.overlayAuto ? strings.t("overlay.autoBadge") : strings.t("overlay.manual")
        font.pixelSize: 9
      }
    }
  }
  Row {
    width: parent.width
    height: 24
    spacing: 6
    Rectangle {
      id: catchChip
      width: catchLabel.implicitWidth + 20; height: 24; radius: 12
      color: host.overlayCatch ? host.chip : "transparent"
      border.width: 1
      border.color: host.overlayCatch ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
      scale: catchMouse.pressed ? 0.95 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(80) } }
      T { host: overlayColumn.host;
        id: catchLabel
        anchors.centerIn: parent
        text: (host.overlayCatch ? "✓ " : "") + strings.t("overlay.catch")
        color: host.fg; font.pixelSize: 10; font.bold: host.overlayCatch
      }
      MouseArea {
        id: catchMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: host.showTip(strings.t("overlay.catchTip"), catchChip)
        onExited: host.hideTip(catchChip)
        onClicked: {
          host.hideTip(catchChip)
          host.toggleOverlayCatch()
        }
      }
    }
    T { host: overlayColumn.host;
      width: parent.width - catchChip.width - 6
      anchors.verticalCenter: parent.verticalCenter
      text: strings.t("overlay.catchHint")
      color: host.dim
      font.pixelSize: 9
      elide: Text.ElideRight
      visible: host.overlayCatch
    }
  }
  T { host: overlayColumn.host;
    width: parent.width
    visible: !host.overlayEnabled
    text: strings.t("overlay.offHint")
    color: host.dim
    font.pixelSize: 10
    wrapMode: Text.WordWrap
  }
  T { host: overlayColumn.host;
    width: parent.width
    text: strings.t("overlay.items")
    color: host.dim
    font.pixelSize: 10
  }
  Flickable {
    id: overlayItemsFlick
    width: parent.width
    height: 30
    clip: true
    contentWidth: overlayItemRow.implicitWidth
    contentHeight: height
    interactive: contentWidth > width
    T { host: overlayColumn.host;
      visible: host.overlayConfig.items.length === 0
      x: 2
      anchors.verticalCenter: parent.verticalCenter
      text: strings.t("overlay.empty")
      color: host.dim
      font.pixelSize: 10
    }
    Row {
      id: overlayItemRow
      height: parent.height
      spacing: 5
      Repeater {
        model: host.overlayConfig.items
        delegate: Rectangle {
          required property var modelData
          required property int index
          readonly property bool imageItem: OverlayModel.isImageItem(modelData)
          readonly property string label: OverlayModel.itemLabel(modelData)
          width: Math.min(150, itemLabel.implicitWidth + (imageItem ? 58 : 30))
          height: 26
          radius: 13
          color: host.chip
          border.width: 1
          border.color: Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.3)
          Image {
            visible: parent.imageItem && status === Image.Ready
            x: 5; width: 20; height: 20
            anchors.verticalCenter: parent.verticalCenter
            source: parent.imageItem ? host.resolveOverlaySource(modelData) : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
          }
          T { host: overlayColumn.host;
            id: itemLabel
            anchors {
              left: parent.left; leftMargin: parent.imageItem ? 28 : 8
              right: removeItem.left; rightMargin: 2
              verticalCenter: parent.verticalCenter
            }
            text: parent.label
            elide: Text.ElideRight
            color: host.fg; font.pixelSize: 11
          }
          T { host: overlayColumn.host;
            id: removeItem
            anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
            text: "×"
            color: removeMouse.containsMouse ? host.urgent : host.dim; font.pixelSize: 13
            Behavior on color { ColorAnimation { duration: Style.duration(80) } }
          }
          MouseArea {
            id: removeMouse
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 28
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: host.showTip(strings.t("overlay.remove"), removeItem)
            onExited: host.hideTip(removeItem)
            onClicked: {
              host.hideTip(removeItem)
              host.removeOverlayItem(index)
            }
          }
        }
      }
    }
  }
  Row {
    width: parent.width
    height: 28
    spacing: 6
    Rectangle {
      width: parent.width - 68; height: 28; radius: 8
      color: "transparent"
      border.width: 1
      border.color: host.overlayItemInputInvalid
        ? host.urgent : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.45)
      TextInput {
        id: overlayItemInput
        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
        verticalAlignment: TextInput.AlignVCenter
        color: host.fg
        font.family: Style.font.family
        font.pixelSize: 10
        selectByMouse: true
        clip: true
        onTextChanged: host.overlayItemInputInvalid = false
        onAccepted: if (host.addOverlayItem(text, true)) text = ""
      }
      T { host: overlayColumn.host;
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        text: strings.t("overlay.itemPlaceholder")
        font.pixelSize: 10
        visible: overlayItemInput.text === "" && !overlayItemInput.activeFocus
      }
    }
    RoundChip { host: overlayColumn.host;
      box: 28
      glyph: "󰉋"
      tip: strings.t("overlay.pickFile")
      onHit: host.pickOverlayImage()
    }
    RoundChip { host: overlayColumn.host;
      box: 28
      glyph: "＋"
      tip: strings.t("overlay.add")
      onHit: if (host.addOverlayItem(overlayItemInput.text, true)) overlayItemInput.text = ""
    }
  }
  SliderRow { host: overlayColumn.host;
    glyph: "󰏰"
    label: strings.t("overlay.count")
    value: host.overlayCount
    minimum: 0; maximum: 200; stepSize: 1; integer: true
    readout: Commons.I18n.formatNumber(host.overlayCount)
    enabled: host.overlayConfig.items.length > 0
    dimmed: host.overlayConfig.items.length === 0
    onMoved: function(value) { host.previewOverlaySetting("count", value) }
  }
  SliderRow { host: overlayColumn.host;
    glyph: "󰔚"
    label: strings.t("overlay.speed")
    value: host.overlaySpeed
    minimum: 0.2; maximum: 3; stepSize: 0.1
    readout: Commons.I18n.formatNumber(host.overlaySpeed, 1) + "×"
    enabled: host.overlayConfig.items.length > 0
    dimmed: host.overlayConfig.items.length === 0
    onMoved: function(value) { host.previewOverlaySetting("speed", value) }
  }
  SliderRow { host: overlayColumn.host;
    glyph: "󰏰"
    label: strings.t("overlay.size")
    value: host.overlaySize
    minimum: 6; maximum: 96; stepSize: 1; integer: true
    readout: Commons.I18n.formatNumber(host.overlaySize) + "px"
    enabled: host.overlayConfig.items.length > 0
    dimmed: host.overlayConfig.items.length === 0
    onMoved: function(value) { host.previewOverlaySetting("size", value) }
  }
  SliderRow { host: overlayColumn.host;
    glyph: "󰃠"
    label: strings.t("overlay.opacity")
    value: host.overlayOpacity
    minimum: 0.1; maximum: 1; stepSize: 0.05
    readout: Commons.I18n.formatNumber(Math.round(host.overlayOpacity * 100)) + "%"
    enabled: host.overlayConfig.items.length > 0
    dimmed: host.overlayConfig.items.length === 0
    onMoved: function(value) { host.previewOverlaySetting("opacity", value) }
  }
}
