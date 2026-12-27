import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: trayMenuRoot
  required property Item host
  required property var strings
  property alias listView: trayMenuList
  x: 0; y: 0; width: parent.width; height: parent.height
  opacity: host.trayMenuOpen ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(130) } }

  Item {
    x: 18; y: 12; width: parent.width - 36; height: 32
    Row {
      id: trayHeaderRow
      anchors { left: parent.left; right: trayClose.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
      spacing: 8
      IconBtn { host: trayMenuRoot.host;
        id: trayBack
        visible: host.trayMenuDepth > 0
        box: 24
        glyph: "󰅁"
        anchors.verticalCenter: parent.verticalCenter
        onHit: host.leaveTraySubmenu()
      }
      T { host: trayMenuRoot.host;
        width: trayHeaderRow.width - (host.trayMenuDepth > 0 ? 32 : 0)
        text: host.trayMenuTitle
        elide: Text.ElideRight
        color: host.fg; font.pixelSize: 13; font.bold: true
      }
    }
    IconBtn { host: trayMenuRoot.host;
      id: trayClose
      box: 24
      glyph: "󰅖"
      ink: host.dim
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      onHit: host.closeTrayMenu()
    }
  }

  ListFlickable { host: trayMenuRoot.host;
    id: trayMenuList
    x: 14; y: 50; width: parent.width - 28
    height: Math.max(0, parent.height - 62)
    contentHeight: host.trayWindowMoveOpen ? trayMoveRow.implicitHeight : trayMenuColumn.implicitHeight
    // Move-to-workspace: the numbered workspaces laid out sideways
    // as chips instead of a tall list. The current one is filled.
    Row {
      id: trayMoveRow
      visible: host.trayWindowMoveOpen
      anchors.horizontalCenter: parent.horizontalCenter
      y: 8
      spacing: 6
      Repeater {
        model: host.trayWindowMoveOpen ? host.trayMenuRows : []
        delegate: Rectangle {
          required property var modelData
          required property int index
          readonly property bool current: host.trayMoveWindow !== null
            && modelData.workspaceId === Number(host.trayMoveWindow.workspaceId)
          readonly property bool selected: host.trayNavIndex === index
          width: 36; height: 36; radius: 10
          color: current ? host.fg
            : ((selected || trayMoveChipMouse.containsMouse) ? host.chip : "transparent")
          border.width: current ? 0 : 1
          border.color: selected && !current ? host.fg
            : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.35)
          T { host: trayMenuRoot.host;
            anchors.centerIn: parent
            text: modelData.text
            color: current ? "#000000" : host.fg
            font.pixelSize: 14; font.bold: current
          }
          MouseArea {
            id: trayMoveChipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: { host.trayNavIndex = index; host.showTip("Move to workspace " + String(modelData.workspaceId), parent) }
            onExited: host.hideTip(parent)
            onClicked: {
              host.performWindowAction("moveToWorkspace", host.trayMoveWindow, modelData.workspaceId)
              host.closeTrayMenu()
            }
          }
        }
      }
    }
    Column {
      id: trayMenuColumn
      visible: !host.trayWindowMoveOpen
      width: trayMenuList.width
      spacing: 0
      Repeater {
        model: host.trayMenuRows
        delegate: Item {
          required property var modelData
          required property int index
          width: trayMenuColumn.width
          height: modelData.isSeparator ? 9 : 28
          opacity: modelData.enabled ? 1 : 0.45
          Rectangle {
            visible: modelData.isSeparator
            anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
            height: 1
            color: host.dim; opacity: 0.25
          }
          Rectangle {
            visible: !modelData.isSeparator
            anchors.fill: parent
            radius: 6
            color: (trayEntryMouse.containsMouse || host.trayNavIndex === index) && modelData.enabled ? host.chip : "transparent"
          }
          G { host: trayMenuRoot.host;
            visible: !modelData.isSeparator && modelData.buttonType !== QsMenuButtonType.None
            width: 18
            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
            horizontalAlignment: Text.AlignHCenter
            text: modelData.checkState === Qt.Checked ? "󰄬" : ""
            font.pixelSize: 11
          }
          G { host: trayMenuRoot.host;
            id: trayRowGlyph
            visible: !modelData.isSeparator && String(modelData.glyph || "") !== ""
            width: 18
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            horizontalAlignment: Text.AlignHCenter
            text: String(modelData.glyph || "")
            color: host.dim; font.pixelSize: 11
          }
          Image {
            id: trayEntryIcon
            visible: !modelData.isSeparator && String(modelData.icon || "") !== ""
            anchors { left: parent.left; leftMargin: 24; verticalCenter: parent.verticalCenter }
            width: 15; height: 15
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 30
            sourceSize.height: 30
            source: String(modelData.icon || "")
          }
          T { host: trayMenuRoot.host;
            visible: !modelData.isSeparator
            anchors {
              left: parent.left
              leftMargin: trayEntryIcon.visible ? 46
                : (modelData.buttonType !== QsMenuButtonType.None ? 26
                : (trayRowGlyph.visible ? 30 : 12))
              right: trayRowActions.visible ? trayRowActions.left
                : (trayRowClose.visible ? trayRowClose.left : traySubmenuGlyph.left)
              rightMargin: 8
              verticalCenter: parent.verticalCenter
            }
            text: modelData.text
            elide: Text.ElideRight
            color: host.fg; font.pixelSize: 11
          }
          G { host: trayMenuRoot.host;
            id: traySubmenuGlyph
            visible: !modelData.isSeparator && modelData.hasChildren
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: "󰅂"
            color: host.dim; font.pixelSize: 11
          }
          MouseArea {
            id: trayEntryMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !modelData.isSeparator && modelData.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onEntered: host.trayNavIndex = index
            onClicked: host.triggerTrayEntry(modelData)
          }
          // Window rows carry a close button so a list of same-app
          // windows can end one without leaving the card.
          Item {
            id: trayRowClose
            visible: !modelData.isSeparator && !!modelData.isWindowRow
            width: 24; height: parent.height
            anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
            G { host: trayMenuRoot.host;
              anchors.centerIn: parent
              text: "󰅖"
              color: trayRowCloseMouse.containsMouse ? host.urgent : host.dim
              font.pixelSize: 12
            }
            MouseArea {
              id: trayRowCloseMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: host.showTip("Close window", parent)
              onExited: host.hideTip(parent)
              onClicked: host.closeWindow(modelData.window)
            }
          }
          // Window rows carry an actions button opening what can be
          // done with that window, one level down in the same card.
          Item {
            id: trayRowActions
            visible: !modelData.isSeparator && !!modelData.isWindowRow
            width: 24; height: parent.height
            anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
            G { host: trayMenuRoot.host;
              anchors.centerIn: parent
              text: "󰅂"
              color: trayRowActionsMouse.containsMouse ? host.fg : host.dim
              font.pixelSize: 12
            }
            MouseArea {
              id: trayRowActionsMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: host.showTip("Window actions", parent)
              onExited: host.hideTip(parent)
              onClicked: host.openWindowActions(modelData)
            }
          }
        }
      }
    }
  }
}

// ================= Page 3: lyrics =================
Item {
  x: 0; y: 0; width: parent.width; height: parent.height
  opacity: view.card3 ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

  T { host: trayMenuRoot.host;
    x: 18; y: 12
    width: parent.width - 36 - overlayChip.width - (host.hasSyncedLines ? offsetGroup.width + 18 : 10)
    text: host.hasMedia ? (host.player.trackArtist !== "" ? host.player.trackArtist + " — " + host.player.trackTitle : host.player.trackTitle) : ""
    elide: Text.ElideRight
    font.pixelSize: 11
  }
  Row {
    id: offsetGroup
    visible: host.hasSyncedLines
    anchors { right: overlayChip.left; rightMargin: 8; verticalCenter: overlayChip.verticalCenter }
    spacing: 4
    Rectangle {
      width: 24; height: 24; radius: 12
      color: host.chip
      T { host: trayMenuRoot.host; anchors.centerIn: parent; text: "−"; color: host.fg; font.pixelSize: 13 }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onEntered: host.showTip(strings.t("lyrics.offset"), parent)
        onExited: host.hideTip(parent)
        onClicked: host.adjustLyricsOffset(-0.1)
      }
    }
    Rectangle {
      width: 54; height: 24; radius: 12
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
      T { host: trayMenuRoot.host;
        anchors.centerIn: parent
        text: host.lyricsOffsetLabel()
        color: host.lyricsOffset !== 0 ? host.fg : host.dim
        font.pixelSize: 10; font.bold: host.lyricsOffset !== 0
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onEntered: host.showTip(strings.t("lyrics.offsetReset"), parent)
        onExited: host.hideTip(parent)
        onClicked: host.clearLyricsOffset()
      }
    }
    Rectangle {
      width: 24; height: 24; radius: 12
      color: host.chip
      T { host: trayMenuRoot.host; anchors.centerIn: parent; text: "+"; color: host.fg; font.pixelSize: 13 }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onEntered: host.showTip(strings.t("lyrics.offset"), parent)
        onExited: host.hideTip(parent)
        onClicked: host.adjustLyricsOffset(0.1)
      }
    }
  }
  Rectangle {
    id: overlayChip
    anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 8 }
    width: overlayChipLabel.implicitWidth + 24; height: 24; radius: 12
    color: host.lyricsOverlayOn ? host.chip : "transparent"
    border.width: 1
    border.color: host.lyricsOverlayOn ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
    T { host: trayMenuRoot.host;
      id: overlayChipLabel
      anchors.centerIn: parent
      text: (host.lyricsOverlayOn ? "✓ " : "") + strings.t("lyrics.overlay")
      color: host.fg; font.pixelSize: 11
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: host.setLyricsOverlay(!host.lyricsOverlayOn)
    }
  }

  // The whole stack of synced lines; the column slides so the line
  // being sung sits in the middle. Click a line to seek to it.
  Item {
    id: lyricCard
    x: 18; y: 30; width: parent.width - 36; height: parent.height - 56
    clip: true
    visible: host.hasSyncedLines
    readonly property real lineH: 34
    Column {
      width: parent.width
      spacing: 4
      y: lyricCard.height / 2 - lyricCard.lineH / 2 - host.lyricIndex * (lyricCard.lineH + spacing)
      Behavior on y { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      Repeater {
        model: host.hasSyncedLines && host.page === host.lyricsPage ? host.lyrics.lines : []
        delegate: T { host: trayMenuRoot.host;
          required property int index
          required property var modelData
          readonly property int dist: Math.abs(index - host.lyricIndex)
          width: parent ? parent.width : 0
          height: lyricCard.lineH
          verticalAlignment: Text.AlignVCenter
          wrapMode: Text.WrapAtWordBoundaryOrAnywhere
          maximumLineCount: 2
          text: modelData.text
          elide: Text.ElideRight
          color: dist === 0 ? host.fg : host.dim
          opacity: dist === 0 ? 1 : Math.max(0.3, 0.85 - dist * 0.2)
          font.pixelSize: dist === 0 ? 14 : 12; font.bold: dist === 0
          MouseArea {
            anchors.fill: parent
            onClicked: {
              var p = host.player
              if (p && p.canSeek && p.positionSupported) host.seekPlayer(p, modelData.time)
            }
          }
        }
      }
    }
  }

  // Plain lyrics when the track has no timestamps, then placeholders
  // for instrumental tracks, misses and idle.
  T { host: trayMenuRoot.host;
    x: 18; y: 30; width: parent.width - 36; height: parent.height - 56
    visible: !host.hasSyncedLines && host.hasPlainLines
    text: host.lyrics ? host.lyrics.plain : ""
    wrapMode: Text.Wrap
    color: host.fg
  }
  T { host: trayMenuRoot.host;
    anchors.centerIn: parent
    visible: !host.hasSyncedLines && !host.hasPlainLines
    text: !host.hasMedia ? "Nothing playing"
      : (host.lyrics && host.lyrics.instrumental ? "Instrumental"
      : (host.lyrics ? "No lyrics found" : "Looking up lyrics…"))
    font.pixelSize: 13
  }
}

// Page dots, shared by both cards; click to switch.
Row {
  anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
  spacing: 6
  opacity: host.takeover === "" && host.expanded && !host.settingsMenuOpen && !host.trayMenuOpen && !host.launcherOpen ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
  Repeater {
    model: host.pageCount
    delegate: Rectangle {
      required property int index
      width: host.page === index ? 14 : 5; height: 5; radius: 2.5
      color: host.page === index ? host.fg : host.dim
      Behavior on width { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }
      MouseArea {
        anchors.fill: parent; anchors.margins: -6
        hoverEnabled: true
        onEntered: host.showTip(["Now playing", "Controls", "System info", "Lyrics"][index] || "", parent)
        onExited: host.hideTip(parent)
        onClicked: host.page = index
      }
    }
  }
}

// Shortcuts are part of the island surface, not the bar.
Row {
  id: settingsShortcutButtons
  x: parent.width - width - 16
  y: 14
  width: host.batteryPresent ? 110 : 52; height: 24
  spacing: 4
  z: 10
  visible: host.takeover === "" && host.expanded && !host.settingsMenuOpen && !host.trayMenuOpen && !host.launcherOpen && host.page === 0
  Rectangle {
    width: 54; height: 24; radius: 12; color: host.chip
    visible: host.batteryPresent
    Row {
      anchors.centerIn: parent
      spacing: 3
      G { host: trayMenuRoot.host;
        text: host.batteryGlyph
        color: host.batteryFraction <= 0.15 ? host.urgent : host.fg
        font.pixelSize: 14
        anchors.verticalCenter: parent.verticalCenter
      }
      T { host: trayMenuRoot.host;
        visible: host.batteryPresent
        text: Commons.I18n.formatNumber(Math.round(host.batteryFraction * 100)) + "%"
        color: host.fg; font.pixelSize: 10
        anchors.verticalCenter: parent.verticalCenter
      }
    }
    MouseArea {
      anchors.fill: parent; hoverEnabled: true
      onEntered: host.showTip(strings.t("battery.title") + " settings", parent)
      onExited: host.hideTip(parent)
      onClicked: host.toggleSettingsMenu("battery")
    }
  }
  RoundChip { host: trayMenuRoot.host;
    box: 24
    glyph: host.ethernetConnected ? "󰈀"
      : (host.connectedWifi ? "󰤨" : (Networking.wifiEnabled ? "󰤭" : "󰤮"))
    ink: host.ethernetConnected || host.connectedWifi ? host.fg : host.dim
    tip: host.ethernetConnected
      ? strings.t("wifi.ethernet") + " · " + String(host.connectedWired.name || "")
      : "Wi-Fi settings"
    onHit: host.toggleSettingsMenu("wifi")
  }
  RoundChip { host: trayMenuRoot.host;
    box: 24
    glyph: host.btConnectedName !== "" ? "󰂱" : (host.btAdapter && host.btAdapter.enabled ? "󰂯" : "󰂲")
    ink: host.btAdapter && host.btAdapter.enabled ? host.fg : host.dim
    tip: "Bluetooth settings"
    onHit: host.toggleSettingsMenu("bluetooth")
  }
}

