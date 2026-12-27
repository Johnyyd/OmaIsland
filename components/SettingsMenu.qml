import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "../ClipboardModel.js" as ClipboardModel
import "../IslandMenus.js" as IslandMenus
import "../NotificationModel.js" as NotificationModel
import "../SystemModel.js" as SystemModel

Item {
  id: settingsMenuRoot
  required property Item host
  required property var strings
  property var pill
  property var wifiIdentityField: wifiIdentityInput
  property var wifiPasswordField: wifiPasswordInput
  property var notifListView: notifList
  property var clipSearchField: clipSearchInput
  property var clipListView: clipList
  property var overlayPageItem: overlayPage
  x: 0; y: 0; width: parent.width; height: parent.height
  opacity: host.settingsMenuOpen ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

  Item {
    x: 18; y: 14; width: parent.width - 36; height: 34
    G { host: settingsMenuRoot.host;
      id: settingsGlyphText
      anchors { left: parent.left; verticalCenter: parent.verticalCenter }
      text: host.settingsGlyph
      font.pixelSize: 23
    }
    Row {
      id: settingsHeaderActions
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      spacing: 10
      T { host: settingsMenuRoot.host;
        visible: host.settingsFocus === "battery"
        text: host.batteryPresent ? Commons.I18n.formatNumber(Math.round(host.batteryFraction * 100)) + "%" : "—"
        color: host.fg; font.pixelSize: 22; font.bold: true
        anchors.verticalCenter: parent.verticalCenter
      }
      Ui.ToggleSwitch {
        visible: host.settingsFocus === "wifi" ? host.wifiTogglable
          : (host.settingsFocus === "bluetooth" ? host.btAdapter !== null
            : host.settingsFocus === "overlay")
        anchors.verticalCenter: parent.verticalCenter
        checked: host.settingsFocus === "wifi"
          ? (host.wifiTogglable && Networking.wifiEnabled)
          : (host.settingsFocus === "bluetooth"
            ? (host.btAdapter !== null && host.btAdapter.enabled)
            : host.overlayEnabled)
        onToggled: {
          if (host.settingsFocus === "wifi") host.toggleWifiRadio()
          else if (host.settingsFocus === "bluetooth") host.toggleBluetoothRadio()
          else if (host.settingsFocus === "overlay") host.toggleSeasonalOverlay()
        }
        foreground: host.fg; accent: host.accent
        trackHeight: 20
      }
      IconBtn { host: settingsMenuRoot.host;
        visible: host.settingsFocus === "weather" || host.settingsFocus === "clocks"
          || host.settingsFocus === "agents" || host.settingsFocus === "notifications"
          || host.settingsFocus === "clipboard"
        glyph: "󰑓"; box: 24; ink: host.dim
        tip: strings.t("menu.refresh")
        anchors.verticalCenter: parent.verticalCenter
        onHit: {
          if (host.settingsFocus === "weather") host.refreshWeather(true)
          else if (host.settingsFocus === "agents") host.refreshAgents()
          else if (host.settingsFocus === "notifications") {
            notifHistoryFile.reload()
            notifArchiveFile.reload()
          }
          else if (host.settingsFocus === "clipboard") clipHistoryFile.reload()
          else host.refreshStatus()
        }
      }
      IconBtn { host: settingsMenuRoot.host; glyph: "󰅖"; box: 24; ink: host.dim; anchors.verticalCenter: parent.verticalCenter; onHit: host.closeSettingsMenu() }
    }
    Column {
      anchors {
        left: settingsGlyphText.right; leftMargin: 10
        right: settingsHeaderActions.left; rightMargin: 12
        verticalCenter: parent.verticalCenter
      }
      spacing: 2
      T { host: settingsMenuRoot.host; width: parent.width; text: host.settingsTitle; elide: Text.ElideRight; color: host.fg; font.pixelSize: 13; font.bold: true }
      T { host: settingsMenuRoot.host; width: parent.width; text: host.settingsStatus; elide: Text.ElideRight; font.pixelSize: 10 }
    }
  }

  // ---- Battery section: level, readings, 24-hour chart, profiles.
  Rectangle {
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 56; width: parent.width - 36; height: 6; radius: 3
    color: host.chip
    Rectangle {
      width: parent.width * host.batteryFraction; height: parent.height; radius: 3
      color: host.batteryFraction <= 0.15 ? host.urgent : host.accent
      Behavior on width { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    }
  }
  Row {
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 74; width: parent.width - 36; height: 26
    spacing: 12
    Repeater {
      model: [
        { label: strings.t("battery.size"), value: host.batteryReading("size") || "—" },
        { label: strings.t("battery.health"), value: host.batteryReading("health") || "—" },
        { label: UPower.onBattery ? strings.t("battery.timeLeft") : strings.t("battery.timeToFull"), value: host.batteryReading("time") || "—" }
      ]
      delegate: Column {
        required property var modelData
        width: (parent.width - 24) / 3
        spacing: 3
        T { host: settingsMenuRoot.host; width: parent.width; text: modelData.label; font.pixelSize: 9; elide: Text.ElideRight }
        T { host: settingsMenuRoot.host; width: parent.width; text: modelData.value; color: host.fg; font.pixelSize: 12; elide: Text.ElideRight }
      }
    }
  }
  Item {
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 108; width: parent.width - 36; height: 12
    T { host: settingsMenuRoot.host; anchors.verticalCenter: parent.verticalCenter; text: strings.t("battery.history").toUpperCase(); font.pixelSize: 8 }
    T { host: settingsMenuRoot.host;
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      text: strings.t("battery.usage24h")
        .arg(Commons.I18n.formatNumber(Math.floor(host.batteryHistory.screen / 3600)))
        .arg(Commons.I18n.formatNumber(Math.floor((host.batteryHistory.screen % 3600) / 60)))
        .arg(Commons.I18n.formatNumber(Math.round(host.batteryHistory.used)))
      font.pixelSize: 9
    }
  }
  Item {
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 124; width: parent.width - 36; height: 50
    Rectangle {
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
      height: 1
      color: host.dim; opacity: 0.18
    }
    Row {
      id: batteryChartRow
      anchors.fill: parent
      spacing: 2
      Repeater {
        model: host.batteryHistory.columns
        delegate: Item {
          required property var modelData
          width: (batteryChartRow.width - 46) / 24
          height: batteryChartRow.height
          Rectangle {
            visible: modelData.level >= 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: modelData.level >= 0 ? Math.max(2, parent.height * modelData.level / 100) : 0
            radius: 1
            color: host.fg; opacity: 0.85
          }
        }
      }
    }
  }
  T { host: settingsMenuRoot.host;
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 184; text: strings.t("battery.powerProfile").toUpperCase(); font.pixelSize: 8
  }
  Row {
    opacity: host.settingsFocus === "battery" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 196; width: parent.width - 36; height: 20
    spacing: 6
    Repeater {
      model: host.powerProfiles
      delegate: Rectangle {
        required property string modelData
        width: (parent.width - 12) / Math.max(1, host.powerProfiles.length)
        height: 20
        radius: 3
        color: host.activePowerProfile === modelData ? host.chip : "transparent"
        border.width: 1
        border.color: host.activePowerProfile === modelData ? host.dim : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        T { host: settingsMenuRoot.host;
          anchors.centerIn: parent
          text: modelData === "power-saver" ? strings.t("battery.profilePowerSaver")
            : (modelData === "balanced" ? strings.t("battery.profileBalanced")
            : (modelData === "performance" ? strings.t("battery.profilePerformance")
            : modelData.charAt(0).toUpperCase() + modelData.slice(1)))
          color: host.fg; font.pixelSize: 9
        }
        MouseArea { anchors.fill: parent; onClicked: host.setPowerProfile(modelData) }
      }
    }
  }

  // ---- Accessories: the charge left in a headset, mouse or keyboard.
  T { host: settingsMenuRoot.host;
    opacity: host.settingsFocus === "battery" && host.accessoryCount > 0 ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 222; text: strings.t("battery.accessories").toUpperCase(); font.pixelSize: 8
  }
  Row {
    opacity: host.settingsFocus === "battery" && host.accessoryCount > 0 ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 234; width: parent.width - 36; height: 22
    spacing: 6
    Repeater {
      model: host.accessoryDevices.slice(0, 3)
      delegate: Rectangle {
        required property var modelData
        readonly property int pct: host.accessoryPercent(modelData)
        width: (parent.width - 6 * (host.accessoryCount - 1)) / Math.max(1, host.accessoryCount)
        height: 22; radius: 6
        color: host.chip
        G { host: settingsMenuRoot.host;
          id: accessoryGlyphText
          anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
          text: host.accessoryGlyph(modelData.type)
          font.pixelSize: 12
        }
        T { host: settingsMenuRoot.host;
          id: accessoryPct
          anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
          text: pct + "%"
          color: host.fg; font.pixelSize: 10; font.bold: true
        }
        T { host: settingsMenuRoot.host;
          anchors {
            left: accessoryGlyphText.right; leftMargin: 5
            right: accessoryPct.left; rightMargin: 4
            verticalCenter: parent.verticalCenter
          }
          text: host.accessoryName(modelData)
          elide: Text.ElideRight
          font.pixelSize: 9
        }
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          onEntered: host.showTip(host.accessoryName(modelData) + " · " + pct + "%", parent)
          onExited: host.hideTip(parent)
        }
      }
    }
  }

  // ---- Wi-Fi section: wired interfaces first, then nearby and saved
  //      networks, connected first.
  Column {
    opacity: host.settingsFocus === "wifi" && !host.wifiPromptOpen ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 2
    Item {
      visible: host.wiredRows.length > 0
      width: parent.width; height: visible ? 16 : 0
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("wifi.ethernet").toUpperCase()
        font.pixelSize: 9
      }
      Rectangle {
        visible: host.wiredRows.length > 0
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: 112; height: 16; radius: 8
        color: host.preferWired ? host.chip : "transparent"
        border.color: host.preferWired ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.45)
        border.width: 1
        T { host: settingsMenuRoot.host;
          anchors.centerIn: parent
          text: (host.preferWired ? "✓ " : "") + strings.t("wifi.preferWired")
          color: host.preferWired ? host.fg : host.dim
          font.pixelSize: 9
        }
        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          onEntered: host.showTip(strings.t("wifi.preferWired"), parent)
          onExited: host.hideTip(parent)
          onClicked: host.togglePreferWired()
        }
      }
    }
    Repeater {
      model: host.wiredRows
      delegate: MenuRow { host: settingsMenuRoot.host;
        required property var modelData
        rowData: modelData
        showMenu: false
        glyph: "󰈀"
        name: (modelData.isDefault ? "★ " : "") + modelData.name
        connected: modelData.connected
        detail: host.wiredDetail(modelData)
      }
    }
    Item {
      visible: host.wiredRows.length > 0
      width: parent.width; height: visible ? 6 : 0
    }
    Item {
      width: parent.width; height: 16
      T { host: settingsMenuRoot.host; anchors.verticalCenter: parent.verticalCenter; text: strings.t("wifi.networks"); font.pixelSize: 9 }
      T { host: settingsMenuRoot.host;
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        text: host.wifiNetworkRows.length > 0 ? strings.t("wifi.available").arg(host.wifiNetworkRows.length) : ""
        font.pixelSize: 9
      }
    }
    ListFlickable { host: settingsMenuRoot.host;
      id: wifiList
      width: parent.width
      height: Math.min(wifiColumn.implicitHeight, host.maxCardH - 54 - 16 - 8)
      contentHeight: wifiColumn.implicitHeight
      Column {
        id: wifiColumn
        width: wifiList.width
        spacing: 2
        Repeater {
          model: host.wifiNetworkRows
          delegate: MenuRow { host: settingsMenuRoot.host;
            required property var modelData
            rowData: modelData
            glyph: host.wifiSignalGlyph(modelData.signal)
            name: (modelData.isDefault ? "★ " : "") + modelData.ssid
            connected: modelData.connected
            detail: host.wifiRowDetail(modelData)
            onActivated: host.pressWifiRow(modelData)
            onMenu: {
              var p = mapToItem(settingsMenuRoot, 0, 0)
              host.openSettingsContext("wifi", modelData, p.x, p.y)
            }
          }
        }
      }
    }
    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.wifiNetworkRows.length === 0
      text: !host.wifiTogglable ? strings.t("wifi.unavailable")
        : !Networking.wifiEnabled ? strings.t("wifi.turnOnToScan")
        : strings.t("wifi.none")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
    Item {
      visible: host.tailscaleInfo && host.tailscaleInfo.present
      width: parent.width; height: visible ? 25 : 0
      MenuRow { host: settingsMenuRoot.host;
        width: parent.width; height: 25
        rowData: host.tailscaleInfo
        showMenu: false
        glyph: "󰖂"
        name: strings.t("wifi.tailscale")
        connected: !!(host.tailscaleInfo.running && host.tailscaleInfo.online)
        detail: host.tailscaleDetail()
        onActivated: host.toggleTailscale()
      }
    }
  }
  // ---- Passphrase form for a new secured network. It replaces the list
  //      inside the same card, so the island keeps its shape.
  Column {
    opacity: host.settingsFocus === "wifi" && host.wifiPromptOpen ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 7
    T { host: settingsMenuRoot.host;
      width: parent.width
      text: strings.t("wifi.connectTitle").arg(host.wifiPromptSsid)
      elide: Text.ElideRight
      color: host.fg; font.pixelSize: 12; font.weight: Font.DemiBold
    }
    T { host: settingsMenuRoot.host; visible: host.wifiPromptEnterprise; text: strings.t("wifi.username"); font.pixelSize: 9 }
    Rectangle {
      visible: host.wifiPromptEnterprise
      width: parent.width; height: 28; radius: 7; color: host.chip
      TextInput {
        id: wifiIdentityInput
        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
        verticalAlignment: TextInput.AlignVCenter
        color: host.fg; font.family: Style.font.family; font.pixelSize: 11
        selectByMouse: true; clip: true
        enabled: !host.wifiPromptBusy
        text: host.wifiPromptIdentity
        onTextChanged: host.wifiPromptIdentity = text
        onAccepted: if (wifiPasswordInput) wifiPasswordInput.forceActiveFocus()
        Keys.onEscapePressed: host.closeWifiPrompt()
      }
    }
    T { host: settingsMenuRoot.host; text: strings.t("wifi.password"); font.pixelSize: 9 }
    Rectangle {
      width: parent.width; height: 28; radius: 7; color: host.chip
      TextInput {
        id: wifiPasswordInput
        anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
        verticalAlignment: TextInput.AlignVCenter
        color: host.fg; font.family: Style.font.family; font.pixelSize: 11
        selectByMouse: true; clip: true
        enabled: !host.wifiPromptBusy
        echoMode: TextInput.Password
        text: host.wifiPromptPassword
        onTextChanged: host.wifiPromptPassword = text
        onAccepted: host.submitWifiPrompt()
        Keys.onEscapePressed: host.closeWifiPrompt()
      }
    }
    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.wifiPromptError !== ""
      text: host.wifiPromptError
      wrapMode: Text.WordWrap
      color: host.urgent; font.pixelSize: 9
    }
    Item {
      width: parent.width; height: 28
      Row {
        anchors.right: parent.right
        spacing: 8
        Rectangle {
          width: 84; height: 28; radius: 7
          color: wifiCancelMouse.containsMouse ? host.chip : "transparent"
          border.width: 1
          border.color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.16)
          T { host: settingsMenuRoot.host; anchors.centerIn: parent; text: strings.t("wifi.cancel"); font.pixelSize: 11 }
          MouseArea {
            id: wifiCancelMouse
            anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: host.closeWifiPrompt()
          }
        }
        Rectangle {
          width: 92; height: 28; radius: 7
          color: Qt.rgba(host.accent.r, host.accent.g, host.accent.b,
            host.wifiPromptBusy ? 0.35 : (wifiConnectMouse.containsMouse ? 0.9 : 0.75))
          T { host: settingsMenuRoot.host;
            anchors.centerIn: parent
            text: host.wifiPromptBusy ? strings.t("wifi.connecting") : strings.t("wifi.connect")
            color: Qt.rgba(0, 0, 0, 0.9)
            font.pixelSize: 11; font.weight: Font.DemiBold
          }
          MouseArea {
            id: wifiConnectMouse
            anchors.fill: parent; hoverEnabled: true
            enabled: !host.wifiPromptBusy
            cursorShape: Qt.PointingHandCursor
            onClicked: host.submitWifiPrompt()
          }
        }
      }
    }
  }

  // ---- Bluetooth section: connected, paired and discovered devices.
  Column {
    opacity: host.settingsFocus === "bluetooth" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 2
    Item {
      width: parent.width; height: 16
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: host.btAdapter && host.btAdapter.discovering ? strings.t("bluetooth.scanning") : strings.t("bluetooth.paired")
        font.pixelSize: 9
      }
      T { host: settingsMenuRoot.host;
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        text: host.bluetoothRows.length > 0 ? strings.t("bluetooth.available").arg(host.bluetoothRows.length) : ""
        font.pixelSize: 9
      }
    }
    ListFlickable { host: settingsMenuRoot.host;
      id: btList
      width: parent.width
      height: Math.min(btColumn.implicitHeight, host.maxCardH - 54 - 16 - 8)
      contentHeight: btColumn.implicitHeight
      Column {
        id: btColumn
        width: btList.width
        spacing: 2
        Repeater {
          model: host.bluetoothRows
          delegate: MenuRow { host: settingsMenuRoot.host;
            required property var modelData
            rowData: modelData
            glyph: modelData.glyph || (modelData.connected ? "󰂱" : "󰂯")
            name: modelData.name
            connected: modelData.connected
            detail: (modelData.pinned ? "★ · " : "") + (modelData.connected
              ? (modelData.battery >= 0
                ? Commons.I18n.formatNumber(Math.round(modelData.battery * 100)) + "%"
                : strings.t("bluetooth.connected"))
              : (modelData.known ? strings.t("bluetooth.saved") : strings.t("bluetooth.availableOne")))
            onActivated: host.pressBluetoothRow(modelData)
            onMenu: {
              var p = mapToItem(settingsMenuRoot, 0, 0)
              host.openSettingsContext("bluetooth", modelData, p.x, p.y)
            }
          }
        }
      }
    }
    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.bluetoothRows.length === 0
      text: !host.btAdapter ? strings.t("bluetooth.noAdapter")
        : !host.btAdapter.enabled ? strings.t("bluetooth.turnOnToScan")
        : strings.t("bluetooth.none")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // ---- Weather section: current conditions and the next days.
  Column {
    opacity: host.settingsFocus === "weather" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 12

    Row {
      width: parent.width; height: 56; spacing: 12
      G { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: host.weatherReport ? host.weatherReport.glyph : "󰖐"
        color: host.weatherReport ? host.accent : host.dim
        font.pixelSize: 40
      }
      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 64
        spacing: 1
        T { host: settingsMenuRoot.host;
          text: host.weatherReport ? host.weatherReport.temp : "—"
          color: host.fg; font.pixelSize: 28; font.bold: true
        }
        T { host: settingsMenuRoot.host;
          width: parent.width
          text: host.weatherReport ? host.weatherReport.condition : strings.t("weather.updating")
          elide: Text.ElideRight
          color: host.fg; font.pixelSize: 12
        }
        T { host: settingsMenuRoot.host;
          width: parent.width
          text: host.weatherReport && host.weatherReport.location !== ""
            ? host.weatherReport.location : strings.t("weather.local")
          elide: Text.ElideRight
          font.pixelSize: 9
        }
      }
    }

    Row {
      width: parent.width; height: 28; spacing: 8
      Repeater {
        model: host.weatherDetails
        delegate: Column {
          required property var modelData
          width: (parent.width - 24) / 4
          spacing: 2
          T { host: settingsMenuRoot.host; width: parent.width; text: modelData.label; font.pixelSize: 8; elide: Text.ElideRight }
          T { host: settingsMenuRoot.host; width: parent.width; text: modelData.value; color: host.fg; font.pixelSize: 11; elide: Text.ElideRight }
        }
      }
    }

    Item {
      width: parent.width; height: 12
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("weather.forecast").toUpperCase(); font.pixelSize: 8
      }
      T { host: settingsMenuRoot.host;
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        visible: host.weatherLoading
        text: strings.t("weather.updating"); font.pixelSize: 9
      }
    }

    Row {
      width: parent.width; height: 46; spacing: 8
      Repeater {
        model: host.weatherDays
        delegate: Column {
          required property var modelData
          width: (parent.width - 16) / 3
          spacing: 1
          T { host: settingsMenuRoot.host;
            anchors.horizontalCenter: parent.horizontalCenter
            text: modelData.label; font.pixelSize: 9
          }
          G { host: settingsMenuRoot.host;
            anchors.horizontalCenter: parent.horizontalCenter
            text: modelData.glyph; font.pixelSize: 18
          }
          T { host: settingsMenuRoot.host;
            anchors.horizontalCenter: parent.horizontalCenter
            text: modelData.high + " / " + modelData.low
            color: host.fg; font.pixelSize: 10
          }
        }
      }
    }

    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.weatherError !== ""
      text: host.weatherError
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // ---- World clock section: home on top, then every configured zone.
  Column {
    opacity: host.settingsFocus === "clocks" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 2

    Item {
      width: parent.width; height: 16
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("clocks.cities").toUpperCase(); font.pixelSize: 9
      }
      T { host: settingsMenuRoot.host;
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        text: host.clockZones.length + ""; font.pixelSize: 9
      }
    }

    ListFlickable { host: settingsMenuRoot.host;
      id: clockList
      width: parent.width
      height: Math.min(clockColumn.implicitHeight, host.maxCardH - 54 - 16 - 8)
      contentHeight: clockColumn.implicitHeight
      Column {
        id: clockColumn
        width: clockList.width
        spacing: 2
        Repeater {
          model: host.clockRows
          delegate: Item {
            required property var modelData
            width: parent.width; height: 38
            G { host: settingsMenuRoot.host;
              id: clockDayGlyph
              anchors { left: parent.left; verticalCenter: parent.verticalCenter }
              text: modelData.day ? "󰖙" : "󰖔"
              color: modelData.day ? host.accent : host.dim
              font.pixelSize: 14
            }
            Column {
              anchors {
                left: clockDayGlyph.right; leftMargin: 10
                right: clockTime.left; rightMargin: 10
                verticalCenter: parent.verticalCenter
              }
              spacing: 1
              T { host: settingsMenuRoot.host;
                width: parent.width
                text: modelData.label
                elide: Text.ElideRight
                color: host.fg; font.pixelSize: 11; font.bold: true
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                text: modelData.sub
                elide: Text.ElideRight
                font.pixelSize: 8
              }
            }
            Column {
              id: clockTime
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              width: 74
              spacing: 1
              T { host: settingsMenuRoot.host;
                width: parent.width
                horizontalAlignment: Text.AlignRight
                text: modelData.time
                color: host.fg; font.pixelSize: 16; font.bold: true
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                horizontalAlignment: Text.AlignRight
                text: modelData.offset
                visible: modelData.offset !== ""
                font.pixelSize: 8
              }
            }
          }
        }
      }
    }

    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.clockZones.length === 0
      text: strings.t("clocks.empty")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // ---- AI usage section: the stock collector's records, compact.
  Column {
    opacity: host.settingsFocus === "agents" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 3

    Item {
      width: parent.width; height: 18
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("agents.header").toUpperCase(); font.pixelSize: 10
      }
      T { host: settingsMenuRoot.host;
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        text: IslandMenus.formatTokens(IslandMenus.totalToday(host.agentRows)) + " " + strings.t("agents.today")
        font.pixelSize: 10
      }
    }

    ListFlickable { host: settingsMenuRoot.host;
      id: agentList
      width: parent.width
      height: Math.min(agentColumn.implicitHeight, host.maxCardH - 54 - 16 - 8)
      contentHeight: agentColumn.implicitHeight
      Column {
        id: agentColumn
        width: agentList.width
        spacing: 2
        Repeater {
          model: host.settingsMenuOpen && host.settingsFocus === "agents" ? host.agentRows : []
          delegate: Item {
            required property var modelData
            width: parent.width; height: modelData.limits.length > 0 ? 60 : 48
            T { host: settingsMenuRoot.host;
              anchors { left: parent.left; top: parent.top }
              width: parent.width - 100
              text: modelData.name
              elide: Text.ElideRight
              color: host.fg; font.pixelSize: 12; font.bold: true
            }
            T { host: settingsMenuRoot.host;
              anchors { right: parent.right; top: parent.top }
              text: modelData.todayText
              color: host.fg; font.pixelSize: 10
            }
            T { host: settingsMenuRoot.host;
              anchors { left: parent.left; top: parent.top; topMargin: 18 }
              width: parent.width - 100
              text: modelData.status !== "" ? modelData.status
                : (modelData.tier !== "" ? modelData.tier : strings.t("agents.noLimits"))
              elide: Text.ElideRight
              font.pixelSize: 9
            }
            Column {
              anchors { right: parent.right; top: parent.top; topMargin: 19 }
              width: 92
              spacing: 2
              visible: modelData.limits.length > 0
              T { host: settingsMenuRoot.host;
                width: parent.width
                horizontalAlignment: Text.AlignRight
                text: modelData.limitLabel + " "
                  + Math.round(modelData.limitPercent * 100) + "%"
                color: modelData.limitPercent >= 0.9 ? host.urgent : host.dim
                font.pixelSize: 9
              }
              Rectangle {
                width: parent.width; height: 4; radius: 2; color: host.chip
                Rectangle {
                  width: parent.width * IslandMenus.clamp01(modelData.limitPercent)
                  height: parent.height; radius: 2
                  color: modelData.limitPercent >= 0.9 ? host.urgent : host.accent
                }
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                horizontalAlignment: Text.AlignRight
                visible: IslandMenus.formatResetAt(modelData.limitResetAt, clock.date.getTime()) !== ""
                text: IslandMenus.formatResetAt(modelData.limitResetAt, clock.date.getTime())
                font.pixelSize: 9
                elide: Text.ElideRight
              }
            }
            T { host: settingsMenuRoot.host;
              anchors { right: parent.right; top: parent.top; topMargin: 19 }
              visible: modelData.limits.length === 0 && modelData.balanceText !== ""
              text: modelData.balanceText + " " + strings.t("agents.left")
              color: host.fg; font.pixelSize: 10
            }
            T { host: settingsMenuRoot.host;
              anchors { right: parent.right; top: parent.top; topMargin: 19 }
              visible: modelData.limits.length === 0 && modelData.balanceText === ""
                && modelData.spendText !== ""
              text: modelData.spendText
              color: host.fg; font.pixelSize: 10
            }
          }
        }
      }
    }

    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.agentRows.length === 0
      text: host.agentsLoading ? strings.t("agents.reading") : strings.t("agents.empty")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // ---- Notification history: recent notifications, newest first.
  //      Clicking a row opens the app it came from.
  Column {
    opacity: host.settingsFocus === "notifications" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 3

    Item {
      width: parent.width; height: 18
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("notifications.recent").toUpperCase(); font.pixelSize: 10
      }
      Row {
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 10
        T { host: settingsMenuRoot.host;
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("notifications.openHint")
          font.pixelSize: 9
        }
        T { host: settingsMenuRoot.host;
          visible: host.notificationEntries.length > 0
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("notifications.clearAll")
          color: notifClearMouse.containsMouse ? host.urgent : host.dim
          font.pixelSize: 9; font.bold: true
          MouseArea {
            id: notifClearMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: host.clearNotificationHistory()
          }
        }
      }
    }

    ListFlickable { host: settingsMenuRoot.host;
      id: notifList
      width: parent.width
      height: Math.min(notifColumn.implicitHeight, host.maxCardH - 54 - 16 - 8)
      contentHeight: notifColumn.implicitHeight
      Column {
        id: notifColumn
        width: notifList.width
        spacing: 2
        Repeater {
          model: host.settingsMenuOpen && host.settingsFocus === "notifications" ? host.notificationEntries : []
          delegate: Item {
            required property var modelData
            required property int index
            width: parent.width; height: 44
            Rectangle {
              anchors.fill: parent
              radius: 6
              color: (notifRowMouse.containsMouse || host.notifNavIndex === index) ? host.chip : "transparent"
            }
            Rectangle {
              x: 4; width: 30; height: 30; radius: 8
              anchors.verticalCenter: parent.verticalCenter
              color: host.chip
              Image {
                id: notifRowIcon
                anchors.centerIn: parent
                width: 20; height: 20
                source: host.notificationRowIcon(modelData)
                sourceSize: Qt.size(40, 40)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: status === Image.Ready && String(source || "").length > 0
              }
              T { host: settingsMenuRoot.host;
                anchors.centerIn: parent
                visible: !notifRowIcon.visible
                text: String(modelData.glyph || "") !== ""
                  ? String(modelData.glyph)
                  : String(modelData.app || modelData.source || "?").charAt(0).toUpperCase()
                color: host.fg; font.pixelSize: 13; font.bold: true
              }
            }
            Column {
              x: 44; width: parent.width - 84
              anchors.verticalCenter: parent.verticalCenter
              spacing: 1
              Item {
                width: parent.width; height: 11
                T { host: settingsMenuRoot.host;
                  anchors.left: parent.left
                  width: parent.width - 44
                  text: String(modelData.app || modelData.source || "")
                  elide: Text.ElideRight
                  font.pixelSize: 9; font.bold: true
                }
                T { host: settingsMenuRoot.host;
                  anchors.right: parent.right
                  text: NotificationModel.relativeTime(modelData.ts, clock.date.getTime() / 1000)
                  font.pixelSize: 9
                }
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                text: modelData.summary
                elide: Text.ElideRight
                color: modelData.urgency >= 2 ? host.urgent : host.fg
                font.pixelSize: 11; font.bold: true
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                visible: String(modelData.body || "") !== ""
                text: modelData.body
                elide: Text.ElideRight
                font.pixelSize: 10
              }
            }
            MouseArea {
              id: notifRowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: host.notifNavIndex = index
              onClicked: host.activateNotification(modelData)
            }
            Item {
              width: 24; height: parent.height
              anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
              G { host: settingsMenuRoot.host;
                anchors.centerIn: parent
                text: "󰅖"
                color: notifDelMouse.containsMouse ? host.urgent : host.dim
                font.pixelSize: 13
              }
              MouseArea {
                id: notifDelMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: host.showTip(strings.t("notifications.delete"), parent)
                onExited: host.hideTip(parent)
                onClicked: host.hideNotification(modelData)
              }
            }
          }
        }
      }
    }

    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.notificationEntries.length === 0
      text: host.notifHiddenKeys.length > 0
        ? strings.t("notifications.cleared") : strings.t("notifications.empty")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // ---- Clipboard history: the plugin's archive, newest first.
  //      The search field filters it; click (or Enter) copies again.
  Column {
    opacity: host.settingsFocus === "clipboard" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 3

    Item {
      width: parent.width; height: 18
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("notifications.recent").toUpperCase(); font.pixelSize: 10
      }
      T { host: settingsMenuRoot.host;
        anchors { right: clipPurgeChip.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        text: host.clipboardEntries.length > 0
          ? strings.tn("clipboard.count", host.clipboardEntries.length).arg(host.clipboardEntries.length) : ""
        font.pixelSize: 9
      }
      Rectangle {
        id: clipPurgeChip
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: clipPurgeLabel.implicitWidth + 16; height: 18; radius: 9
        color: host.clipPurgeArmed ? host.urgent : host.chip
        opacity: (host.clipPurgeArmed || host.clipPurgeCandidates().length > 0) ? 1 : 0.45
        T { host: settingsMenuRoot.host;
          id: clipPurgeLabel
          anchors.centerIn: parent
          text: host.clipPurgeLabel()
          color: host.clipPurgeArmed ? "#FFFFFF" : host.fg
          font.pixelSize: 9; font.bold: host.clipPurgeArmed
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.purgeOldClipboard()
        }
      }
    }
    Rectangle {
      width: parent.width; height: 28; radius: 8; color: host.chip
      T { host: settingsMenuRoot.host;
        visible: clipSearchInput.text === "" && !clipSearchInput.activeFocus
        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
        text: strings.t("clipboard.search")
        color: host.dim; font.pixelSize: 11
      }
      TextInput {
        id: clipSearchInput
        anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        color: host.fg
        font.family: Style.font.family
        font.pixelSize: 11
        clip: true
        onTextChanged: { host.clipQuery = text; host.clipNavIndex = -1 }
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Down) { host.clipNavMove(1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { host.clipNavMove(-1); event.accepted = true }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { host.clipActivateCurrent(); event.accepted = true }
          else if (event.key === Qt.Key_Escape) {
            if (text !== "") text = ""
            else host.closeSettingsMenu()
            event.accepted = true
          }
        }
      }
    }
    ListFlickable { host: settingsMenuRoot.host;
      id: clipList
      width: parent.width
      height: Math.min(clipColumn.implicitHeight, host.maxCardH - 54 - 52 - 8)
      contentHeight: clipColumn.implicitHeight
      Column {
        id: clipColumn
        width: clipList.width
        spacing: 2
        Repeater {
          model: host.settingsMenuOpen && host.settingsFocus === "clipboard" ? host.clipFilteredEntries : []
          delegate: Item {
            required property var modelData
            required property int index
            width: parent.width; height: 44
            Rectangle {
              anchors.fill: parent
              radius: 6
              color: (clipRowMouse.containsMouse || host.clipNavIndex === index) ? host.chip : "transparent"
            }
            Rectangle {
              x: 4; width: 30; height: 30; radius: 8
              anchors.verticalCenter: parent.verticalCenter
              color: host.chip
              Image {
                id: clipThumb
                anchors.centerIn: parent
                width: 22; height: 22
                source: modelData.type === "image" ? "file://" + modelData.path : ""
                sourceSize: Qt.size(44, 44)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: modelData.type === "image" && status === Image.Ready
              }
              G { host: settingsMenuRoot.host;
                anchors.centerIn: parent
                visible: !clipThumb.visible
                text: modelData.type === "image" ? "IMG" : "󰅌"
                color: host.dim
                font.pixelSize: modelData.type === "image" ? 8 : 13
                font.bold: modelData.type === "image"
              }
            }
            Column {
              x: 42; width: parent.width - 116
              anchors.verticalCenter: parent.verticalCenter
              spacing: 1
              T { host: settingsMenuRoot.host;
                width: parent.width
                text: ClipboardModel.kindLabel(modelData)
                elide: Text.ElideRight
                font.pixelSize: 9; font.bold: true
              }
              T { host: settingsMenuRoot.host;
                width: parent.width
                text: ClipboardModel.previewText(modelData)
                elide: Text.ElideRight
                color: host.fg
                font.pixelSize: 11; font.bold: true
              }
            }
            MouseArea {
              id: clipRowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onEntered: {
                host.clipNavIndex = index
                if (modelData.type === "image") {
                  var ep = mapToItem(settingsMenuRoot, clipRowMouse.mouseX, clipRowMouse.mouseY)
                  host.clipPreviewSrc = "file://" + modelData.path
                  host.clipPreviewX = ep.x
                  host.clipPreviewY = ep.y
                }
              }
              onPositionChanged: function(mouse) {
                if (modelData.type === "image") {
                  var pp = mapToItem(settingsMenuRoot, mouse.x, mouse.y)
                  host.clipPreviewSrc = "file://" + modelData.path
                  host.clipPreviewX = pp.x
                  host.clipPreviewY = pp.y
                }
              }
              onExited: host.clipPreviewSrc = ""
              onClicked: host.copyClipboardEntry(modelData)
            }
            Item {
              width: 24; height: parent.height
              anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
              G { host: settingsMenuRoot.host;
                anchors.centerIn: parent
                text: "󰓅"
                color: host.isClipPinned(modelData) ? host.fg : host.dim
                font.pixelSize: 13
              }
              MouseArea {
                id: clipPinMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: host.showTip(host.isClipPinned(modelData) ? strings.t("clipboard.unpin") : strings.t("clipboard.pin"), parent)
                onExited: host.hideTip(parent)
                onClicked: host.toggleClipPin(modelData)
              }
            }
            Item {
              width: 24; height: parent.height
              anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
              G { host: settingsMenuRoot.host;
                anchors.centerIn: parent
                text: "󰅖"
                color: clipDelMouse.containsMouse ? host.urgent : host.dim
                font.pixelSize: 13
              }
              MouseArea {
                id: clipDelMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: host.showTip(strings.t("clipboard.delete"), parent)
                onExited: host.hideTip(parent)
                onClicked: host.hideClipboardEntry(modelData)
              }
            }
          }
        }
      }
    }

    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.clipboardEntries.length === 0
      text: strings.t("clipboard.empty")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
    T { host: settingsMenuRoot.host;
      width: parent.width
      visible: host.clipboardEntries.length > 0 && host.clipFilteredEntries.length === 0
      text: strings.t("clipboard.noResults")
      wrapMode: Text.WordWrap
      font.pixelSize: 10
    }
  }

  // Enlarged preview of the image under the cursor.
  Item {
    visible: host.clipPreviewSrc !== "" && host.settingsFocus === "clipboard"
    z: 30
    x: Math.max(6, Math.min(host.clipPreviewX + 16, width > 0 ? settingsMenuRoot.width - 150 - 6 : 0))
    y: Math.max(6, Math.min(host.clipPreviewY + 16, settingsMenuRoot.height - 110 - 6))
    width: 150; height: 110
    Rectangle {
      anchors.fill: parent; radius: 10; color: host.chip
      Image {
        anchors.fill: parent; anchors.margins: 4
        source: host.clipPreviewSrc
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        visible: status === Image.Ready
      }
    }
  }

  // ---- Focus timer: custom duration, countdown, start/pause/reset.
  Column {
    opacity: host.settingsFocus === "timer" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 12

    T { host: settingsMenuRoot.host;
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      text: host.timerFormat(host.timerRemaining)
      color: host.timerRunning
        ? (host.timerPhase === "break" ? host.green : host.fg) : host.dim
      font.pixelSize: 36; font.bold: true
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 8
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("timer.focusFor")
        color: host.dim; font.pixelSize: 11
      }
      Rectangle {
        width: 68; height: 30; radius: 8
        color: host.chip
        border.width: 1
        border.color: focusMinutesInput.activeFocus
          ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        opacity: host.timerRunning ? 0.45 : 1
        TextInput {
          id: focusMinutesInput
          anchors.fill: parent
          anchors.leftMargin: 6; anchors.rightMargin: 6
          verticalAlignment: TextInput.AlignVCenter
          horizontalAlignment: TextInput.AlignHCenter
          color: host.fg; font.family: Style.font.family; font.pixelSize: 13
          selectByMouse: true
          enabled: !host.timerRunning
          inputMethodHints: Qt.ImhDigitsOnly
          validator: IntValidator { bottom: 1; top: SystemModel.maxDurationMinutes }
          text: host.timerMinutesText
          onTextChanged: host.timerMinutesText = text
          onEditingFinished: if (acceptableInput) host.timerCommitMinutes(text)
          onAccepted: host.timerCommitMinutes(text)
          Keys.onEscapePressed: {
            text = String(Math.round(host.timerFocusDuration / 60))
            focus = false
          }
        }
      }
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("timer.minutes")
        color: host.dim; font.pixelSize: 11
      }
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 8
      Rectangle {
        width: silenceLabel.implicitWidth + 28; height: 28; radius: 14
        color: host.timerSilence ? host.chip : "transparent"
        border.width: 1
        border.color: host.timerSilence ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        T { host: settingsMenuRoot.host;
          id: silenceLabel
          anchors.centerIn: parent
          text: (host.timerSilence ? "✓ " : "") + strings.t("timer.silence")
          color: host.fg; font.pixelSize: 11
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            var turningOff = host.timerSilence
            host.timerSilence = !host.timerSilence
            if (turningOff) host.endTimerSilence()
            host.saveIslandState()
          }
        }
      }
      Rectangle {
        width: pomodoroLabel.implicitWidth + 28; height: 28; radius: 14
        color: host.timerPomodoro ? host.chip : "transparent"
        border.width: 1
        border.color: host.timerPomodoro ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        T { host: settingsMenuRoot.host;
          id: pomodoroLabel
          anchors.centerIn: parent
          text: (host.timerPomodoro ? "✓ " : "") + strings.t("timer.pomodoro")
          color: host.fg; font.pixelSize: 11
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: { host.timerPomodoro = !host.timerPomodoro; host.saveIslandState() }
        }
      }
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 10
      Rectangle {
        width: 104; height: 34; radius: 17
        color: host.fg
        T { host: settingsMenuRoot.host;
          anchors.centerIn: parent
          text: host.timerRunning ? strings.t("timer.pause") : strings.t("timer.start")
          color: "#000000"; font.pixelSize: 13; font.bold: true
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (host.timerRunning || host.timerCommitMinutes(focusMinutesInput.text))
              host.timerToggle()
          }
        }
      }
      Rectangle {
        width: 84; height: 34; radius: 17
        color: "transparent"
        border.width: 1; border.color: Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        T { host: settingsMenuRoot.host;
          anchors.centerIn: parent
          text: strings.t("timer.reset")
          color: host.fg; font.pixelSize: 13
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: host.timerReset()
        }
      }
    }
    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      width: parent.width * 0.72; height: 1
      color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.12)
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: 8
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("timer.shutdown")
        font.pixelSize: 11
      }
      Rectangle {
        width: 58; height: 28; radius: 8
        color: host.chip
        border.width: 1
        border.color: shutdownMinutesInput.activeFocus
          ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        opacity: shutdownProc.running ? 0.45 : 1
        TextInput {
          id: shutdownMinutesInput
          anchors.fill: parent
          anchors.leftMargin: 5; anchors.rightMargin: 5
          verticalAlignment: TextInput.AlignVCenter
          horizontalAlignment: TextInput.AlignHCenter
          color: host.fg; font.family: Style.font.family; font.pixelSize: 12
          selectByMouse: true
          enabled: !shutdownProc.running
          inputMethodHints: Qt.ImhDigitsOnly
          validator: IntValidator { bottom: 1; top: SystemModel.maxDurationMinutes }
          text: host.shutdownMinutesText
          onTextChanged: host.shutdownMinutesText = text
          onAccepted: host.applyShutdownMinutes(text)
          Keys.onEscapePressed: {
            text = String(host.shutdownPreset || 30)
            focus = false
          }
        }
      }
      T { host: settingsMenuRoot.host;
        anchors.verticalCenter: parent.verticalCenter
        text: strings.t("timer.minutes")
        color: host.dim; font.pixelSize: 10
      }
      Rectangle {
        width: shutdownActionLabel.implicitWidth + 22; height: 28; radius: 14
        color: host.shutdownEndAt > 0
          && SystemModel.durationMinutes(host.shutdownMinutesText) === host.shutdownPreset
          ? host.chip : "transparent"
        border.width: 1
        border.color: host.shutdownEndAt > 0
          ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
        opacity: shutdownProc.running ? 0.45 : 1
        T { host: settingsMenuRoot.host;
          id: shutdownActionLabel
          anchors.centerIn: parent
          text: host.shutdownEndAt <= 0 ? strings.t("timer.schedule")
            : SystemModel.durationMinutes(host.shutdownMinutesText) === host.shutdownPreset
              ? strings.t("timer.cancelShutdown").arg(host.timerFormat(host.shutdownRemaining))
              : strings.t("timer.reschedule")
          color: host.fg; font.pixelSize: 10
        }
        MouseArea {
          anchors.fill: parent
          enabled: !shutdownProc.running
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: host.applyShutdownMinutes(shutdownMinutesInput.text)
        }
      }
    }
  }

  // ---- Seasonal overlay: choose a preset or build a custom item list.
  OverlaySettingsPage { id: overlayPage; host: settingsMenuRoot.host; strings: settingsMenuRoot.strings }

  // ---- Displays: pick the screen the pill lives on, jump focus to a
  //      monitor, and see which display is which at a glance.
  Column {
    opacity: host.settingsFocus === "displays" ? 1 : 0
    visible: opacity > 0.01
    x: 18; y: 54; width: parent.width - 36
    spacing: 10

    T { host: settingsMenuRoot.host;
      width: parent.width
      text: strings.t("displays.pill")
      color: host.dim
      font.pixelSize: 11
    }
    Row {
      spacing: 6
      Repeater {
        model: host.screenChoiceChips
        delegate: Rectangle {
          required property var modelData
          readonly property bool chosen: host.screenChoice === modelData.value
          width: chipText.implicitWidth + 20; height: 26; radius: 13
          color: chosen ? host.chip : "transparent"
          border.width: 1
          border.color: chosen ? host.fg : Qt.rgba(host.dim.r, host.dim.g, host.dim.b, 0.55)
          T { host: settingsMenuRoot.host;
            id: chipText
            anchors.centerIn: parent
            text: modelData.label
            color: host.fg; font.pixelSize: 11; font.bold: chosen
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: host.saveScreenChoice(modelData.value)
          }
        }
      }
    }
    Rectangle {
      width: parent.width; height: 1
      color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.12)
    }
    Column {
      width: parent.width
      spacing: 4
      Repeater {
        model: host.monitorRows
        delegate: Rectangle {
          required property var modelData
          required property int index
          readonly property bool hasFocus: modelData.name === host.focusedMonitorName
          readonly property bool hostsPill: modelData.name === host.islandScreenName
          readonly property bool chosen:
            host.settingsFocus === "displays" && host.displaysNavIndex === index
          width: parent.width; height: 30; radius: 8
          color: chosen ? host.chip : "transparent"
          border.width: 1
          border.color: Qt.rgba(host.dim.r, host.dim.g, host.dim.b, chosen ? 0.9 : 0.3)
          Row {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 8
            T { host: settingsMenuRoot.host;
              text: modelData.name
              color: host.fg; font.pixelSize: 12; font.bold: hasFocus
              width: Math.min(implicitWidth, 96)
              elide: Text.ElideRight
            }
            T { host: settingsMenuRoot.host;
              text: modelData.w + "×" + modelData.h
              color: host.dim; font.pixelSize: 11
            }
            T { host: settingsMenuRoot.host;
              text: Math.round(modelData.scale * 100) + "%"
              color: host.dim; font.pixelSize: 11
            }
            T { host: settingsMenuRoot.host;
              text: "@" + modelData.x + "," + modelData.y
              color: host.dim; font.pixelSize: 11
            }
          }
          Row {
            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 6
            Rectangle {
              visible: hostsPill
              width: hereText.implicitWidth + 14; height: 16; radius: 8
              color: host.chip
              border.width: 1
              border.color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.3)
              T { host: settingsMenuRoot.host;
                id: hereText
                anchors.centerIn: parent
                text: strings.t("displays.here")
                color: host.fg; font.pixelSize: 9; font.bold: true
              }
            }
            T { host: settingsMenuRoot.host;
              visible: hasFocus
              text: "●"
              color: host.fg; font.pixelSize: 10
              anchors.verticalCenter: parent.verticalCenter
            }
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              host.displaysNavIndex = index
              host.focusDisplay(modelData.name)
            }
          }
        }
      }
    }
  }

  // ---- Row action menu: floats over the list so the card stays put.
  Item {
    id: settingsContextLayer
    visible: host.settingsContextOpen
    z: 30
    x: 0; y: 46; width: parent.width; height: parent.height - 46
    MouseArea { anchors.fill: parent; onClicked: host.closeSettingsContext() }
    Rectangle {
      id: settingsContextCard
      readonly property real menuW: 196
      readonly property real menuH: settingsContextColumn.implicitHeight + 8
      x: Math.max(8, Math.min(host.settingsContextX + 24, parent.width - menuW - 8))
      y: Math.max(4, Math.min(host.settingsContextY - 46 + 27, parent.height - menuH - 8))
      width: menuW
      height: menuH
      radius: 10
      color: Qt.rgba(0, 0, 0, 0.94)
      border.width: 1
      border.color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.18)
      Column {
        id: settingsContextColumn
        x: 4; y: 4; width: parent.width - 8
        spacing: 0
        Repeater {
          model: host.settingsContextActions
          delegate: Rectangle {
            required property var modelData
            width: parent.width; height: 28; radius: 6
            color: settingsContextRowMouse.containsMouse ? host.chip : "transparent"
            T { host: settingsMenuRoot.host;
              anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
              text: modelData.label
              elide: Text.ElideRight
              color: modelData.danger ? host.urgent : host.fg
              font.pixelSize: 11
            }
            MouseArea {
              id: settingsContextRowMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: host.settingsContextAction(modelData.id)
            }
          }
        }
      }
    }
  }
  // Vertical wheel over a scrollable list is consumed by the list
  // itself; over the rest of the menu it reaches the pill's wheel
  // handler and moves to the neighbouring menu. A sideways wheel or
  // touchpad swipe still moves between menus anywhere. This
  // transparent layer only handles the horizontal wheel: clicks,
  // drags and hovers pass through to the rows and lists below.
  Item {
    anchors.fill: parent
    z: 40
    visible: settingsMenuRoot.opacity > 0
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      orientation: Qt.Horizontal
      onWheel: function(event) {
        event.accepted = true
        pill.wheelHorizontal(event.angleDelta.x, event.angleDelta.y)
      }
    }
  }
}
