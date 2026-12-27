import QtQuick
import Quickshell
import Quickshell.Wayland
import "../ScreenModel.js" as ScreenModel

// Picture-in-picture overlay: ScreencopyView mirrors the player's whole
// window live into a small always-on-top box, so a playing video stays
// visible while working in other windows. The hover controls switch
// the box between Move mode (dragging repositions it) and Frame mode
// (dragging selects the exact region to show instead; right-drag or
// Alt-drag frames in either mode) — for a browser window, just the
// video area. Clicking the box toggles playback; the corner buttons
// focus the real window or dismiss it.
//
// The box mirrors whatever texture the compositor holds for the source
// window. A player that stops presenting while its window sits on
// another workspace — Qt players such as Media Viewer do — therefore
// stays frozen on its last frame there; that pause is in the app, not
// the capture. Players that keep presenting while hidden (mpv,
// browsers) stream into the box from any workspace.

PanelWindow {
  id: pipShell
  required property Item host
  property bool active: false
  property var sourceToplevel: null
  property bool isMedia: false
  property string placeholderArt: ""
  property string placeholderText: ""
  property string focusTip: "Show window"
  property real defaultOffsetX: 16
  property real defaultOffsetY: 56
  signal closeRequested()
  signal activateRequested()
  signal toggleMediaRequested()
  signal previousMediaRequested()
  signal nextMediaRequested()

  // The region of the window shown in the box, as fractions of
  // the window. It starts as the whole window; right-dragging (or
  // Alt-dragging) on the box selects the exact region to show instead.
  // Switching to another source window drops the manual selection.
  // What a plain left-drag on the box does: "move" repositions the box,
  // "frame" selects the region to show. Switched by the corner buttons,
  // so trackpads never need right-drag or Alt chords. Right-drag and
  // Alt-drag always frame, in either mode.
  property string pipMode: "move"
  // Resizing the captured window kills its toplevel-export session: the
  // view stops and falls back to the placeholder. Cycling the capture
  // source through null renegotiates the session at the new size. One
  // layout change can kill several sessions in a row (a cover window
  // opening, then closing, resizes the source twice), and a stop that
  // lands while the box is inactive must not be the last retry — so a
  // watchdog keeps cycling the capture until frames arrive again,
  // instead of trusting a single restart attempt to stick.
  property bool pipCapturing: true
  property bool pipRestartPending: false
  Timer {
    id: recaptureTimer
    interval: 150
    repeat: false
    onTriggered: {
      pipShell.pipRestartPending = false
      if (!pipShell.sourceToplevel) {
        // The box hid while this restart was queued; capturing now would
        // only warn about a missing source. A new source re-arms the
        // capture through onSourceToplevelChanged.
        return
      }
      pipShell.pipCapturing = true
      try { pipView.captureFrame() } catch (e) {}
    }
  }
  function restartPipCapture() {
    if (!pipShell.active || pipShell.pipRestartPending) return
    pipShell.pipRestartPending = true
    pipShell.pipCapturing = false
    recaptureTimer.restart()
  }
  Timer {
    id: pipWatchdog
    interval: 800
    repeat: true
    running: pipShell.active && !pipView.hasContent && !pipShell.pipRestartPending
    onTriggered: pipShell.restartPipCapture()
  }
  onActiveChanged: if (active) restartPipCapture()
  property bool pipManual: false
  property real manX: 0
  property real manY: 0
  property real manW: 1
  property real manH: 1
  readonly property var pipCrop: pipShell.pipManual
    ? ({ x: pipShell.manX, y: pipShell.manY, w: pipShell.manW, h: pipShell.manH })
    : ({ x: 0, y: 0, w: 1, h: 1 })
  onSourceToplevelChanged: {
    pipShell.pipManual = false
    if (pipShell.active) pipShell.restartPipCapture()
  }
  readonly property bool pipCropped: pipCrop.x > 0.001 || pipCrop.y > 0.001
    || pipCrop.w < 0.999 || pipCrop.h < 0.999
  readonly property real pipAsp: pipView.sourceSize.width > 0
    ? (pipShell.pipCrop.w * pipView.sourceSize.width)
      / Math.max(1, pipShell.pipCrop.h * pipView.sourceSize.height)
    : 16 / 9
  property real userW: 0
  readonly property real pipW: {
    var asp = pipShell.pipAsp
    var w = pipShell.userW > 0 ? pipShell.userW : Math.min(420, 320 * asp)
    w = Math.max(180, Math.min(800, w))
    if (w / asp > 560) w = 560 * asp
    return w
  }
  readonly property real pipH: pipShell.pipW / pipShell.pipAsp
  // Free placement: -1 keeps the default bottom-right corner; dragging
  // the box sets an explicit position on its screen.
  property real posX: -1
  property real posY: -1
  // The box lives on the screen showing its source window, so a video
  // playing on the second display keeps its PiP there instead of
  // floating over the primary one. A window on no screen yet (starting
  // up, or reporting geometry late) falls back to the island's screen.
  readonly property var targetScreen: {
    var list = sourceToplevel && sourceToplevel.screens ? sourceToplevel.screens : []
    for (var i = 0; i < list.length; i++)
      if (ScreenModel.isReal(list[i])) return list[i]
    return host.islandScreen
  }
  screen: pipShell.targetScreen
  readonly property real screenW: pipShell.screen && pipShell.screen.width > 0 ? pipShell.screen.width : 1366
  readonly property real screenH: pipShell.screen && pipShell.screen.height > 0 ? pipShell.screen.height : 768
  // A dragged position is clamped into whichever screen the box is on
  // now, so a window moving to a smaller display cannot strand it off
  // the edge.
  readonly property real effX: pipShell.posX >= 0
    ? Math.max(0, Math.min(pipShell.posX, pipShell.screenW - pipShell.pipW))
    : Math.max(0, pipShell.screenW - pipShell.pipW - pipShell.defaultOffsetX)
  readonly property real effY: pipShell.posY >= 0
    ? Math.max(0, Math.min(pipShell.posY, pipShell.screenH - pipShell.pipH))
    : Math.max(0, pipShell.screenH - pipShell.pipH - pipShell.defaultOffsetY)
  anchors { top: true; left: true }
  margins { left: pipShell.effX; top: pipShell.effY }
  implicitWidth: pipShell.pipW
  implicitHeight: pipShell.pipH
  visible: pipShell.active
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  // Overlay, not Top: a fullscreen window covers the Top layer, which
  // would hide the box exactly while the user is watching video or has
  // another app fullscreen — the moments PiP is wanted.
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  mask: Region { item: pipBox }

  Rectangle {
    id: pipBox
    anchors.fill: parent
    radius: 12
    color: "#000000"
    clip: true
    border.width: 1
    border.color: Qt.rgba(host.fg.r, host.fg.g, host.fg.b, 0.18)

    // Hover tracked at the box level, not via pipMouse.containsMouse:
    // the corner buttons' own MouseAreas would steal the hover from the
    // box's MouseArea underneath them and make the controls flicker.
    HoverHandler {
      id: pipHover
      Component.onCompleted: parent = pipShell.contentItem
    }

    ScreencopyView {
      id: pipView
      x: -pipShell.pipCrop.x * width
      y: -pipShell.pipCrop.y * height
      width: pipBox.width / pipShell.pipCrop.w
      height: pipBox.height / pipShell.pipCrop.h
      live: pipShell.active
      paintCursor: false
      captureSource: pipShell.pipCapturing ? pipShell.sourceToplevel : null
      constraintSize: pipShell.pipCropped ? Qt.size(1280, 1280) : Qt.size(640, 640)
      onStopped: pipShell.restartPipCapture()
      onHasContentChanged: if (!hasContent) pipShell.restartPipCapture()
    }
    // Placeholder until the window produces frames (for example
    // while it sits on another workspace): the track art keeps the box
    // meaningful, with the title when there is no art.
    Item {
      anchors.fill: parent
      visible: !pipView.hasContent
      Image {
        id: pipArt
        anchors.fill: parent
        source: pipShell.placeholderArt
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: status === Image.Ready
      }
      T { host: pipShell.host;
        anchors.centerIn: parent
        width: parent.width - 32
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        visible: !pipArt.visible
        text: pipShell.placeholderText
        color: host.fg
        font.pixelSize: 12
      }
    }
    Rectangle {
      id: pipSel
      visible: pipMouse.framing
      x: Math.min(pipMouse.pressX, pipMouse.mouseX)
      y: Math.min(pipMouse.pressY, pipMouse.mouseY)
      width: Math.abs(pipMouse.mouseX - pipMouse.pressX)
      height: Math.abs(pipMouse.mouseY - pipMouse.pressY)
      color: Qt.rgba(host.accent.r, host.accent.g, host.accent.b, 0.18)
      border.width: 1.5
      border.color: host.accent
    }
    MouseArea {
      id: pipMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      property real pressX: 0
      property real pressY: 0
      property real startX: 0
      property real startY: 0
      property real baseX: 0
      property real baseY: 0
      property real baseW: 1
      property real baseH: 1
      property int pressButton: Qt.NoButton
      property bool moving: false
      property bool framing: false
      property bool frameArmed: false
      cursorShape: framing ? Qt.CrossCursor
        : (moving ? Qt.SizeAllCursor
        : (pipShell.pipMode === "frame" ? Qt.CrossCursor : Qt.PointingHandCursor))
      onPressed: function(mouse) {
        pressX = mouse.x; pressY = mouse.y
        pressButton = mouse.button
        startX = pipShell.effX; startY = pipShell.effY
        var c = pipShell.pipCrop
        baseX = c.x; baseY = c.y; baseW = c.w; baseH = c.h
        frameArmed = mouse.button === Qt.RightButton
          || (mouse.button === Qt.LeftButton
            && ((mouse.modifiers & Qt.AltModifier) !== 0 || pipShell.pipMode === "frame"))
        framing = false
        moving = false
      }
      onPositionChanged: function(mouse) {
        if (!pressed) return
        if (frameArmed) {
          if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 6)
            framing = true
          return
        }
        if (!moving && pressButton === Qt.LeftButton
            && Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 6)
          moving = true
        if (!moving) return
        pipShell.posX = Math.max(0, Math.min(Math.max(0, pipShell.screenW - pipShell.pipW),
          startX + mouse.x - pressX))
        pipShell.posY = Math.max(0, Math.min(Math.max(0, pipShell.screenH - pipShell.pipH),
          startY + mouse.y - pressY))
      }
      onReleased: function(mouse) {
        if (framing) {
          var x0 = Math.max(0, Math.min(width, Math.min(pressX, mouse.x)))
          var x1 = Math.max(0, Math.min(width, Math.max(pressX, mouse.x)))
          var y0 = Math.max(0, Math.min(height, Math.min(pressY, mouse.y)))
          var y1 = Math.max(0, Math.min(height, Math.max(pressY, mouse.y)))
          if (x1 - x0 > 24 && y1 - y0 > 24) {
            pipShell.manX = baseX + (x0 / width) * baseW
            pipShell.manY = baseY + (y0 / height) * baseH
            pipShell.manW = Math.max(0.04, ((x1 - x0) / width) * baseW)
            pipShell.manH = Math.max(0.04, ((y1 - y0) / height) * baseH)
            pipShell.pipManual = true
          }
        } else if (!moving && pressButton === Qt.LeftButton) {
          if (pipShell.isMedia) pipShell.toggleMediaRequested()
          else pipShell.activateRequested()
        }
        framing = false
        moving = false
        frameArmed = false
      }
      onCanceled: {
        framing = false
        moving = false
        frameArmed = false
      }
    }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      orientation: Qt.Vertical
      onWheel: function(event) {
        var dy = event.angleDelta.y
        if (dy === 0) return
        event.accepted = true
        var base = pipShell.userW > 0 ? pipShell.userW : pipShell.pipW
        pipShell.userW = Math.max(180, Math.min(800, base + dy * 0.25))
      }
    }
    Row {
      visible: pipShell.isMedia && host.player && host.player.canControl
        && (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
      anchors.centerIn: parent
      spacing: 8
      IconBtn { host: pipShell.host;
        box: 36
        glyph: "󰒮"
        ink: "#ffffff"
        tip: "Previous"
        onHit: pipShell.previousMediaRequested()
      }
      IconBtn { host: pipShell.host;
        box: 44
        glyph: host.playing ? "󰏤" : "󰐊"
        ink: "#ffffff"
        tip: host.playing ? "Pause" : "Play"
        onHit: pipShell.toggleMediaRequested()
      }
      IconBtn { host: pipShell.host;
        box: 36
        glyph: "󰒭"
        ink: "#ffffff"
        tip: "Next"
        onHit: pipShell.nextMediaRequested()
      }
    }
    Rectangle {
      visible: (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
      anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
      width: pipHint.implicitWidth + 16; height: 22; radius: 6
      color: Qt.rgba(0, 0, 0, 0.55)
      T { host: pipShell.host;
        id: pipHint
        anchors.centerIn: parent
        text: pipShell.pipMode === "frame"
          ? (pipShell.isMedia ? "Drag to frame the video" : "Drag to frame region")
          : "Drag to move the box"
        color: "#ffffff"
        font.pixelSize: 10
      }
    }
    Row {
      visible: (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
      anchors { top: parent.top; right: parent.right; margins: 8 }
      spacing: 8
      RoundChip { host: pipShell.host;
        box: 28
        glyph: "󰆾"
        tip: "Move mode: drag the box"
        active: pipShell.pipMode === "move"
        activeFill: Qt.rgba(host.accent.r, host.accent.g, host.accent.b, 0.35)
        ink: pipShell.pipMode === "move" ? host.accent : "#ffffff"
        onHit: pipShell.pipMode = "move"
      }
      RoundChip { host: pipShell.host;
        box: 28
        glyph: "󰆞"
        tip: "Frame mode: drag to select a region"
        active: pipShell.pipMode === "frame"
        activeFill: Qt.rgba(host.accent.r, host.accent.g, host.accent.b, 0.35)
        ink: pipShell.pipMode === "frame" ? host.accent : "#ffffff"
        onHit: pipShell.pipMode = "frame"
      }
      IconBtn { host: pipShell.host;
        visible: pipShell.pipManual
        box: 28
        glyph: "󰊔"
        ink: "#ffffff"
        tip: "Show whole window"
        onHit: pipShell.pipManual = false
      }
      IconBtn { host: pipShell.host;
        box: 28
        glyph: "󰊓"
        ink: "#ffffff"
        tip: pipShell.focusTip
        onHit: pipShell.activateRequested()
      }
      IconBtn { host: pipShell.host;
        box: 28
        glyph: "󰅖"
        ink: "#ffffff"
        tip: "Close picture-in-picture"
        onHit: pipShell.closeRequested()
      }
    }
    // Resize grip in the top-left corner; the bottom-right corner stays
    // fixed while dragging. Scrolling on the box also sets the width;
    // height follows the video aspect. Double-clicking resets the size
    // and position to the automatic bottom-right default.
    Item {
      visible: !pipMouse.moving && !pipMouse.framing && (pipHover.hovered || pipMouse.containsMouse || pipResize.containsMouse)
      x: 7; y: 7; width: 16; height: 16
      opacity: 0.85
      Rectangle { x: 0; y: 0; width: 14; height: 2; color: "#ffffff" }
      Rectangle { x: 0; y: 0; width: 2; height: 14; color: "#ffffff" }
      Rectangle { x: 5; y: 5; width: 9; height: 2; color: "#ffffff" }
      Rectangle { x: 5; y: 5; width: 2; height: 9; color: "#ffffff" }
    }
    MouseArea {
      id: pipResize
      x: 0; y: 0; width: 30; height: 30
      hoverEnabled: true
      cursorShape: Qt.SizeBDiagCursor
      property real dragX: 0
      property real dragW: 0
      property real dragRight: 0
      property real dragBottom: 0
      onPressed: function(mouse) {
        dragX = mouse.x
        dragW = pipShell.userW > 0 ? pipShell.userW : pipShell.pipW
        dragRight = pipShell.effX + pipShell.pipW
        dragBottom = pipShell.effY + pipShell.pipH
        pipShell.posX = pipShell.effX
        pipShell.posY = pipShell.effY
      }
      onPositionChanged: function(mouse) {
        if (!pressed) return
        var w = Math.max(180, Math.min(800, dragW + (dragX - mouse.x)))
        if (w / pipShell.pipAsp > 560) w = 560 * pipShell.pipAsp
        pipShell.userW = w
        pipShell.posX = Math.max(0, dragRight - w)
        pipShell.posY = Math.max(0, dragBottom - w / pipShell.pipAsp)
      }
      onDoubleClicked: {
        pipShell.userW = 0
        pipShell.posX = -1
        pipShell.posY = -1
      }
    }
  }
}
