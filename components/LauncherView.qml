import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: launcherViewRoot
  required property Item host
  required property var strings
  property alias inputField: launcherInput
  property alias listView: launcherList
  anchors.fill: parent
  z: 25
  opacity: host.launcherOpen ? 1 : 0
  visible: opacity > 0.01
  Behavior on opacity { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }

  Item {
    id: launcherHeader
    x: 0; y: 0; width: parent.width; height: 58

    IconBtn { host: launcherViewRoot.host;
      id: launcherMenuBack
      anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
      visible: host.launcherMenuCanGoBack()
      box: 30
      glyph: "󰁍"
      ink: host.dim
      tip: strings.t("launcher.menuBack")
      onHit: {
        host.backLauncherMenu()
        if (launcherInput) launcherInput.forceActiveFocus()
      }
    }

    G { host: launcherViewRoot.host;
      id: launcherSearchGlyph
      anchors {
        left: parent.left
        leftMargin: 18
        verticalCenter: parent.verticalCenter
      }
      visible: !launcherMenuBack.visible
      text: host.launcherMenuView ? "󰍜" : "󰍉"
      color: host.launcherSearching ? host.accent : host.fg
      font.pixelSize: 20
    }

    Row {
      id: launcherActions
      anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
      spacing: 4

      IconBtn { host: launcherViewRoot.host;
        visible: host.launcherQuery !== ""
        box: 26
        glyph: "󰅖"
        ink: host.dim
        tip: strings.t("launcher.clear")
        onHit: {
          host.setLauncherQuery("")
          if (launcherInput) launcherInput.forceActiveFocus()
        }
      }
      Rectangle {
        width: 36; height: 20; radius: 10
        color: launcherEsc.containsMouse ? host.chip : Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.06)
        T { host: launcherViewRoot.host;
          anchors.centerIn: parent
          text: "esc"
          font.pixelSize: 9
          color: host.dim
        }
        MouseArea {
          id: launcherEsc
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: host.closeLauncher()
        }
      }
    }

    TextInput {
      id: launcherInput
      anchors {
        left: launcherMenuBack.visible ? launcherMenuBack.right : launcherSearchGlyph.right
        leftMargin: launcherMenuBack.visible ? 8 : 13
        right: launcherActions.left; rightMargin: 8
        verticalCenter: parent.verticalCenter
      }
      height: 34
      verticalAlignment: TextInput.AlignVCenter
      color: host.fg
      selectionColor: host.accent
      selectedTextColor: "#000000"
      font.family: Style.font.family
      font.pixelSize: 17
      selectByMouse: true
      clip: true
      focus: host.launcherOpen
      onTextChanged: if (host.launcherQuery !== text) host.setLauncherQuery(text)
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          if (host.launcherQuery !== "") host.setLauncherQuery("")
          else host.closeLauncher()
          event.accepted = true
        }
        else if (event.key === Qt.Key_Down) { host.moveLauncher(1); event.accepted = true }
        else if (event.key === Qt.Key_Up) { host.moveLauncher(-1); event.accepted = true }
        else if (event.key === Qt.Key_PageDown) { host.moveLauncher(6); event.accepted = true }
        else if (event.key === Qt.Key_PageUp) { host.moveLauncher(-6); event.accepted = true }
        else if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Left)
                 && host.launcherQuery === "") {
          host.backLauncherMenu()
          event.accepted = true
        }
        else if (event.key === Qt.Key_Tab) {
          host.moveLauncher((event.modifiers & Qt.ShiftModifier) ? -1 : 1)
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          host.activateLauncher()
          event.accepted = true
        }
        if (event.key === Qt.Key_Alt) host.launcherMenuAltHeld = true
      }
      Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Alt) host.launcherMenuAltHeld = false
      }
    }

    T { host: launcherViewRoot.host;
      anchors.fill: launcherInput
      verticalAlignment: Text.AlignVCenter
      visible: !launcherInput.text && !launcherInput.preeditText
      text: host.launcherMenuView
        ? host.launcherMenuTitle() + "…"
        : strings.t("launcher.placeholder")
      color: host.dim
      font.pixelSize: 17
      elide: Text.ElideRight
    }
  }

  Rectangle {
    x: 16; y: 58; width: parent.width - 32; height: 1
    color: host.chip
  }

  ListView {
    id: launcherList
    x: 8; y: 62; width: parent.width - 16
    height: Math.max(0, parent.height - 62 - 30)
    model: host.launcherResults
    spacing: 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    currentIndex: host.launcherIndex

    delegate: Rectangle {
      id: launcherRow
      required property var modelData
      required property int index
      width: launcherList.width
      height: 42
      radius: 8
      opacity: launcherRow.modelData.disabled ? 0.46 : 1
      color: index === host.launcherIndex ? host.chip
        : (rowMouse.containsMouse ? Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.06) : "transparent")

      Rectangle {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        width: 26; height: 26; radius: 7
        color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.08)

        Image {
          id: rowAppIcon
          anchors.centerIn: parent
          width: 18; height: 18
          sourceSize: Qt.size(36, 36)
          fillMode: Image.PreserveAspectFit
          asynchronous: true
          visible: String(source || "").length > 0 && status !== Image.Error
          source: {
            var row = launcherRow.modelData
            var iconName = row.appIcon || (row.kind === "app" || row.kind === "window" ? row.icon : "")
            if (!iconName) return ""
            // Window rows carry an already resolved image or file URL;
            // iconPath() only takes bare names.
            var resolved = String(iconName)
            if (resolved.indexOf("image://") === 0 || resolved.indexOf("file://") === 0)
              return resolved
            var appLibrary = host.shell ? host.shell.appLibrary : null
            if (appLibrary && typeof appLibrary.iconSource === "function")
              return appLibrary.iconSource(iconName)
            return Quickshell.iconPath(iconName, true)
          }
        }
        Text {
          anchors.centerIn: parent
          visible: String(rowAppIcon.source || "").length === 0
            || rowAppIcon.status === Image.Error
          width: 36
          height: parent.height
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: launcherRow.modelData.kind === "app" ? "󰀻"
            : (launcherRow.modelData.glyph || "󰈔")
          color: host.fg
          // The selected menu font may not contain Nerd Font glyphs
          // (for example OpenMono); per-entry iconFont can override.
          font.family: launcherRow.modelData.iconFont || "JetBrainsMono Nerd Font"
          font.pixelSize: 18
        }
      }

      Column {
        anchors {
          left: parent.left; leftMargin: 44
          right: host.launcherMenuView ? launcherChevron.left : launcherKind.left
          rightMargin: 8
          verticalCenter: parent.verticalCenter
        }
        spacing: 1
        T { host: launcherViewRoot.host;
          width: parent.width
          text: launcherRow.modelData.title || ""
          elide: Text.ElideRight
          color: host.fg; font.pixelSize: 13; font.bold: true
        }
        T { host: launcherViewRoot.host;
          width: parent.width
          text: launcherRow.modelData.subtitle || ""
          elide: Text.ElideRight
          font.pixelSize: 10
        }
      }

      T { host: launcherViewRoot.host;
        id: launcherKind
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        visible: !host.launcherMenuView
        text: launcherRow.modelData.kind === "app" ? strings.t("launcher.application")
          : launcherRow.modelData.kind === "window" ? strings.t("launcher.window")
          : launcherRow.modelData.kind === "command" ? strings.t("launcher.omarchy")
          : (launcherRow.modelData.kind === "menu-entry" || launcherRow.modelData.kind === "menu-row"
            || launcherRow.modelData.kind === "menu-app" || launcherRow.modelData.kind === "menu-root"
            || launcherRow.modelData.kind === "menu-info")
            ? strings.t("launcher.omarchyMenuType")
          : launcherRow.modelData.kind === "menu-back" ? strings.t("launcher.menuBack")
          : launcherRow.modelData.kind === "folder" ? strings.t("launcher.folder")
          : launcherRow.modelData.kind === "file" ? strings.t("launcher.file")
          : strings.t("launcher.web")
        font.pixelSize: 9
      }

      G { host: launcherViewRoot.host;
        id: launcherChevron
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        visible: host.launcherMenuView && Number(launcherRow.modelData.childCount || 0) > 0
        text: "›"
        color: index === host.launcherIndex ? host.fg : host.dim
        font.pixelSize: 19
      }

      MouseArea {
        id: rowMouse
        anchors.fill: parent
        enabled: !launcherRow.modelData.disabled && launcherRow.modelData.kind !== "menu-info"
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: host.launcherIndex = launcherRow.index
        onClicked: host.activateLauncherResult(launcherRow.modelData)
      }
    }
  }

  T { host: launcherViewRoot.host;
    anchors.centerIn: launcherList
    visible: host.launcherResults.length === 0
    text: strings.t("launcher.noResults")
    font.pixelSize: 12
  }

  Item {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 8 }
    height: 20
    T { host: launcherViewRoot.host;
      anchors.verticalCenter: parent.verticalCenter
      text: host.launcherMenuView
        ? strings.t("launcher.menuHint")
        : strings.t("launcher.hint")
      font.pixelSize: 10
    }
    T { host: launcherViewRoot.host;
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      text: host.launcherSearching ? strings.t("launcher.searching")
        : strings.t("launcher.results").arg(host.launcherResults.length)
      font.pixelSize: 10
    }
  }
}
      }
    }

