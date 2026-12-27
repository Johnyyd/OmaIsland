import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui

Item {
  id: lyricsPageRoot
  required property Item host
  required property var strings
  x: 0; y: 0; width: parent.width; height: parent.height
  opacity: view.card3 ? 1 : 0
  visible: opacity > 0
  Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

  T { host: lyricsPageRoot.host;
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
      T { host: lyricsPageRoot.host; anchors.centerIn: parent; text: "−"; color: host.fg; font.pixelSize: 13 }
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
      T { host: lyricsPageRoot.host;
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
      T { host: lyricsPageRoot.host; anchors.centerIn: parent; text: "+"; color: host.fg; font.pixelSize: 13 }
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
    T { host: lyricsPageRoot.host;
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
        delegate: T { host: lyricsPageRoot.host;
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
  T { host: lyricsPageRoot.host;
    x: 18; y: 30; width: parent.width - 36; height: parent.height - 56
    visible: !host.hasSyncedLines && host.hasPlainLines
    text: host.lyrics ? host.lyrics.plain : ""
    wrapMode: Text.Wrap
    color: host.fg
  }
  T { host: lyricsPageRoot.host;
    anchors.centerIn: parent
    visible: !host.hasSyncedLines && !host.hasPlainLines
    text: !host.hasMedia ? "Nothing playing"
      : (host.lyrics && host.lyrics.instrumental ? "Instrumental"
      : (host.lyrics ? "No lyrics found" : "Looking up lyrics…"))
    font.pixelSize: 13
  }
}
