import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Column {
  id: systemPageRoot
  required property Item host
  required property var strings
      anchors { right: parent.right; bottom: parent.bottom }
      spacing: 3
      T { host: root; anchors.right: parent.right; text: "↓ " + host.rate(host.rxRate); color: host.fg; font.pixelSize: 11 }
      T { host: root; anchors.right: parent.right; text: "↑ " + host.rate(host.txRate); font.pixelSize: 11 }
    }
  }
}

// Storage: every filesystem on the machine, mounted ones first.
Item {
  opacity: view.card2 ? 1 : 0
  visible: opacity > 0 && host.driveRows.length > 0
  x: 18; y: 128; width: parent.width - 36; height: visible ? 14 : 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  T { host: root;
    anchors.verticalCenter: parent.verticalCenter
    text: strings.t("storage.title").toUpperCase()
    font.pixelSize: 9
  }
  T { host: root;
    visible: host.driveRows.length > host.drivesShown
    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
    text: strings.t("storage.more").arg(host.driveRows.length - host.drivesShown)
    font.pixelSize: 9
  }
}
Column {
  opacity: view.card2 ? 1 : 0
  visible: opacity > 0 && host.driveRows.length > 0
  enabled: view.card2
  x: 18; y: 146; width: parent.width - 36
  spacing: 4
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  Repeater {
    model: host.driveRows.slice(0, host.drivesShown)
    delegate: Item {
      required property var modelData
      width: parent.width; height: 36
      G { host: root;
        anchors { left: parent.left; top: parent.top }
        text: host.storageGlyph(modelData)
        color: modelData.mounted ? host.fg : host.dim
        font.pixelSize: 13
      }
      T { host: root;
        x: 22; y: 0; width: parent.width - 22 - 130
        text: modelData.mounted ? modelData.mount : modelData.name
        elide: Text.ElideRight
        color: modelData.mounted ? host.fg : host.dim
        font.pixelSize: 10; font.bold: modelData.mounted
      }
      T { host: root;
        anchors { right: parent.right; top: parent.top }
        text: host.storageRight(modelData)
        color: host.fg; font.pixelSize: 10
      }
      Rectangle {
        x: 22; y: 17; width: parent.width - 22; height: 5; radius: 2.5
        color: host.chip
        Rectangle {
          height: parent.height; radius: 2.5
          width: parent.width * (modelData.pct !== null && modelData.pct !== undefined ? modelData.pct / 100 : 0)
          color: modelData.pct !== null && modelData.pct >= 85 ? host.urgent : host.accent
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        }
      }
      T { host: root;
        x: 22; y: 25; width: parent.width - 22
        text: host.storageDetail(modelData)
        elide: Text.ElideRight
        font.pixelSize: 9
      }
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: modelData.mounted ? Qt.PointingHandCursor : Qt.ArrowCursor
        onEntered: host.showTip(host.storageTip(modelData), parent)
        onExited: host.hideTip(parent)
        onClicked: if (modelData.mounted && modelData.mount)
          Quickshell.execDetached(["xdg-open", modelData.mount])
      }
    }
  }
}

// Opacity: drag or scroll to change how see-through the pill is; the
// value updates live and is saved once the adjustment settles.
Row {
  x: 18; y: 134 + host.drivesShift; width: parent.width - 36; height: 20
  spacing: 10
  opacity: view.card2 ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  T { host: root; id: opLabel; anchors.verticalCenter: parent.verticalCenter; text: "Opacity"; font.pixelSize: 10 }
  Item {
    id: opTrack
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width - opLabel.width - opValue.width - 20; height: 20
    readonly property real lo: 0.3
    readonly property real frac: (host.bodyOpacity - lo) / (1 - lo)
    Rectangle {
      anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
      height: 4; radius: 2; color: host.chip
      Rectangle { width: parent.width * Math.max(0, Math.min(1, opTrack.frac)); height: parent.height; radius: 2; color: host.fg }
    }
    Rectangle {
      x: opTrack.width * Math.max(0, Math.min(1, opTrack.frac)) - width / 2
      anchors.verticalCenter: parent.verticalCenter
      width: 12; height: 12; radius: 6; color: host.fg
      scale: opMouse.pressed ? 1.15 : 1
      Behavior on scale { NumberAnimation { duration: Style.duration(80) } }
    }
    MouseArea {
      id: opMouse
      anchors.fill: parent
      hoverEnabled: true
      function setFrom(mx) {
        var f = Math.max(0, Math.min(1, mx / opTrack.width))
        host.dragOpacity = opTrack.lo + f * (1 - opTrack.lo)
      }
      onEntered: host.showTip("Pill opacity", opTrack)
      onExited: host.hideTip(opTrack)
      onPressed: function(m) { opacitySave.stop(); setFrom(m.x) }
      onPositionChanged: function(m) { if (pressed) setFrom(m.x) }
      onReleased: if (host.dragOpacity >= 0) host.saveOpacity(host.dragOpacity)
      onCanceled: if (host.dragOpacity >= 0) host.saveOpacity(host.dragOpacity)
    }
  }
  T { host: root; id: opValue; anchors.verticalCenter: parent.verticalCenter; width: 30; horizontalAlignment: Text.AlignRight; text: Math.round(host.bodyOpacity * 100) + "%"; color: host.fg; font.pixelSize: 11 }
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    orientation: Qt.Vertical
    onWheel: function(event) {
      var dy = event.angleDelta.y
      if (dy === 0) return
      event.accepted = true
      host.nudgeOpacity(dy > 0 ? 1 : -1)
    }
  }
}

