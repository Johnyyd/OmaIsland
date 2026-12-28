import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: systemPageRoot
  anchors.fill: parent
  required property Item host
  required property var strings
  // ================= Page 2: quick launch + system glance =================
  Row {
    x: 0; y: 16; width: parent.width
    spacing: 14
    leftPadding: (parent.width - (7 * 40 + 6 * 14)) / 2
    opacity: view.card2 ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
    Repeater {
      model: [
        { g: "󰹑", n: "Screenshot", c: ["omarchy", "capture", "screenshot"] },
        { g: "󰈊", n: "Color picker", c: ["hyprpicker", "-a"] },
        { g: "󰅌", n: "Clipboard history", section: "clipboard" },
        { g: "󰞅", n: "Emoji picker", c: ["omarchy", "menu", "emoji"] },
        { g: "󰊄", n: "Copy text from screen", c: ["omarchy", "capture", "text"] },
        { g: "󰌾", n: "Lock screen", c: ["omarchy", "system", "lock"] },
        { g: "󰍔", n: "Peek desktop", peek: true }
      ]
      delegate: RoundChip {
        host: systemPageRoot.host
        required property var modelData
        box: 40
        glyphSize: 18
        glyph: modelData.g
        tip: modelData.n
        onHit: modelData.peek ? host.togglePeekDesktop()
          : (modelData.section ? host.toggleSettingsMenu(modelData.section) : host.launch(modelData.c))
      }
    }
  }

  // System glance: CPU sparkline, memory bar, network rates.
  Row {
    x: 18; y: 72; width: parent.width - 36; height: 52
    spacing: 14
    opacity: view.card2 ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

    Item {
      width: (parent.width - 28) / 3; height: parent.height
      T { host: systemPageRoot.host; text: "CPU"; font.pixelSize: 10 }
      T { host: systemPageRoot.host; anchors.right: parent.right; text: Math.round(host.cpuNow * 100) + "%"; color: host.fg; font.pixelSize: 11; font.bold: true }
      Row {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 32
        spacing: 1
        Repeater {
          model: host.histLen
          delegate: Rectangle {
            required property int index
            readonly property real v: {
              var i = index - (host.histLen - host.cpuHist.length)
              return i >= 0 ? host.cpuHist[i] : 0
            }
            width: (parent.width - (host.histLen - 1)) / host.histLen
            height: Math.max(2, v * 32)
            anchors.bottom: parent.bottom
            radius: 1
            color: v > 0.8 ? host.urgent : host.accent
            opacity: v > 0 ? 1 : 0.25
          }
        }
      }
    }

    Item {
      width: (parent.width - 28) / 3; height: parent.height
      T { host: systemPageRoot.host; text: "RAM"; font.pixelSize: 10 }
      T { host: systemPageRoot.host; anchors.right: parent.right; text: host.memNow + "%"; color: host.fg; font.pixelSize: 11; font.bold: true }
      Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 12 }
        height: 8; radius: 4; color: host.chip
        Rectangle {
          height: parent.height; radius: 4
          color: host.memNow > 85 ? host.urgent : host.accent
          width: parent.width * host.memNow / 100
          Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        }
      }
    }

    Item {
      width: (parent.width - 28) / 3; height: parent.height
      T { host: systemPageRoot.host; text: "NET"; font.pixelSize: 10 }
      Column {
        anchors { right: parent.right; bottom: parent.bottom }
        spacing: 3
        T { host: systemPageRoot.host; anchors.right: parent.right; text: "↓ " + host.rate(host.rxRate); color: host.fg; font.pixelSize: 11 }
        T { host: systemPageRoot.host; anchors.right: parent.right; text: "↑ " + host.rate(host.txRate); font.pixelSize: 11 }
      }
    }
  }

  // Storage: every filesystem on the machine, mounted ones first.
  Item {
    opacity: view.card2 ? 1 : 0
    visible: opacity > 0 && host.driveRows.length > 0
    x: 18; y: 128; width: parent.width - 36; height: visible ? 14 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
    T { host: systemPageRoot.host;
      anchors.verticalCenter: parent.verticalCenter
      text: strings.t("storage.title").toUpperCase()
      font.pixelSize: 9
    }
    T { host: systemPageRoot.host;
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
        G { host: systemPageRoot.host;
          anchors { left: parent.left; top: parent.top }
          text: host.storageGlyph(modelData)
          color: modelData.mounted ? host.fg : host.dim
          font.pixelSize: 13
        }
        T { host: systemPageRoot.host;
          x: 22; y: 0; width: parent.width - 22 - 130
          text: modelData.mounted ? modelData.mount : modelData.name
          elide: Text.ElideRight
          color: modelData.mounted ? host.fg : host.dim
          font.pixelSize: 10; font.bold: modelData.mounted
        }
        T { host: systemPageRoot.host;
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
        T { host: systemPageRoot.host;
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
    T { host: systemPageRoot.host; id: opLabel; anchors.verticalCenter: parent.verticalCenter; text: "Opacity"; font.pixelSize: 10 }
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
    T { host: systemPageRoot.host; id: opValue; anchors.verticalCenter: parent.verticalCenter; width: 30; horizontalAlignment: Text.AlignRight; text: Math.round(host.bodyOpacity * 100) + "%"; color: host.fg; font.pixelSize: 11 }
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

}
