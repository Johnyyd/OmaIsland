import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons
import "../OverlayModel.js" as OverlayModel

PanelWindow {
  id: seasonalWindow
  required property Item host
  property var overlayScreen: null
  // Rebuilt only when the particle list changes, so unrelated slider edits
  // (count, speed, size, opacity) do not reload the image loaders.
  readonly property string sourceKey: host.overlayItemsKey
  property var imageSources: []
  readonly property var staticSources: imageSources.filter(function(source) {
    return !OverlayModel.isGifItem(source)
  })
  readonly property var gifSources: imageSources.filter(function(source) {
    return OverlayModel.isGifItem(source)
  })
  // What each item in the list draws and where it comes from, resolved once
  // per config change instead of once per particle per frame.
  readonly property var itemMeta: {
    var items = host.overlayConfig.items
    var out = []
    for (var i = 0; i < items.length; i++) {
      var item = String(items[i] || "")
      var image = OverlayModel.isImageItem(item)
      var gif = image && OverlayModel.isGifItem(item)
      out.push({
        image: image,
        gif: gif,
        source: image ? host.resolveOverlaySource(item) : ""
      })
    }
    return out
  }
  readonly property bool hasStaticItems: {
    var list = itemMeta
    for (var i = 0; i < list.length; i++)
      if (list[i].image && !list[i].gif) return true
    return false
  }
  // Landing shelves for this display: visible window tops (tiled, floating
  // and pinned alike) plus the screen bottom. Rebuilt only when Hyprland's
  // toplevel list or their geometry/workspace changes.
  readonly property real catchFade: 0.9
  readonly property var catchSurfaces: {
    if (!host.overlayCatch || !overlayScreen) return []
    var mon = Hyprland.monitorFor(overlayScreen)
    var monIpc = mon && mon.lastIpcObject ? mon.lastIpcObject : {}
    var special = monIpc.specialWorkspace && monIpc.specialWorkspace.name
      ? String(monIpc.specialWorkspace.name) : ""
    var activeId = mon && mon.activeWorkspace ? Number(mon.activeWorkspace.id) : NaN
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    var windows = []
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      if (!toplevel) continue
      var ipc = toplevel.lastIpcObject || {}
      var at = ipc.at
      var size = ipc.size
      if (!at || !size) continue
      var ws = toplevel.workspace || ipc.workspace || null
      windows.push({
        x: Number(at[0]), y: Number(at[1]),
        w: Number(size[0]), h: Number(size[1]),
        workspaceId: ws && ws.id !== undefined ? Number(ws.id) : NaN,
        workspaceName: ws && ws.name !== undefined ? String(ws.name) : "",
        monitorName: toplevel.monitor && toplevel.monitor.name
          ? String(toplevel.monitor.name) : "",
        pinned: ipc.pinned === true,
        hidden: ipc.hidden === true,
        mapped: ipc.mapped !== false,
        // Hyprland's fullscreen flag is a bitfield: bit 2 is true fullscreen,
        // bit 1 is only maximized (still a visible window top).
        fullscreen: (Number(ipc.fullscreen) & 2) !== 0
      })
    }
    return OverlayModel.catchSurfaces(windows, {
      x: Number(overlayScreen.x) || 0,
      y: Number(overlayScreen.y) || 0,
      width: width, height: height,
      activeWorkspaceId: activeId,
      specialWorkspaceName: special,
      monitorName: overlayScreen.name ? String(overlayScreen.name) : ""
    })
  }
  readonly property var catchOptions: {
    if (!host.overlayCatch) return null
    var surfaces = catchSurfaces
    if (!surfaces || surfaces.length === 0) return null
    return {
      surfaces: surfaces,
      settle: Math.max(2, Number(host.overlaySize) * 0.32)
    }
  }
  property var particles: []
  property int frameTick: 0
  property int loaderRevision: 0
  // Particle indices that need a Text or ShaderEffectSource delegate. They
  // are updated imperatively and only reassigned when membership changes, so
  // the Repeaters are not rebuilt every animation frame.
  property var glyphIndices: []
  property var gifIndices: []
  readonly property var canvasItem: overlayCanvasLoader.item
  // Recompute image boxes only when the image, its real pixel size or the
  // item size changes, not on every animation frame.
  readonly property var itemBoxes: {
    var revision = loaderRevision
    var size = host.overlaySize
    var boxes = []
    for (var i = 0; i < itemMeta.length; i++) {
      var meta = itemMeta[i]
      if (!meta.image) {
        boxes.push({ width: size * 0.75, height: size * 0.75 })
      } else {
        var loader = imageLoader(meta.source)
        boxes.push(OverlayModel.imageBox(size,
          loader && loader.sourceSize ? loader.sourceSize.width : 0,
          loader && loader.sourceSize ? loader.sourceSize.height : 0))
      }
    }
    return boxes
  }

  screen: overlayScreen
  anchors { top: true; right: true; bottom: true; left: true }
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  visible: host.overlayEnabled
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  WlrLayershell.namespace: "omaisland-seasonal-overlay"
  mask: Region {}

  function syncImageSources() {
    var next = OverlayModel.uniqueImages(host.overlayConfig.items)
      .map(function(item) { return host.resolveOverlaySource(item) })
    if (JSON.stringify(next) === JSON.stringify(imageSources)) return
    imageSources = next
  }
  function reloadCanvasImages() {
    var canvas = canvasItem
    if (!canvas || !hasStaticItems) return
    for (var i = 0; i < imageSources.length; i++)
      if (!OverlayModel.isGifItem(imageSources[i]))
        canvas.loadImage(imageSources[i])
  }
  function sameIndices(left, right) {
    if (left.length !== right.length) return false
    for (var i = 0; i < left.length; i++) if (left[i] !== right[i]) return false
    return true
  }
  function syncParticleIndices() {
    var list = particles
    var meta = itemMeta
    var nextGlyph = []
    var nextGif = []
    for (var i = 0; i < list.length; i++) {
      var info = meta[list[i].itemIndex]
      if (!info) continue
      if (info.gif) nextGif.push(i)
      else if (!info.image) nextGlyph.push(i)
    }
    if (!sameIndices(nextGlyph, glyphIndices)) glyphIndices = nextGlyph
    if (!sameIndices(nextGif, gifIndices)) gifIndices = nextGif
  }
  function resetParticles() {
    particles = OverlayModel.spawn(width, height, host.overlayCount, host.overlayConfig.items)
    frameTick++
    syncParticleIndices()
    if (canvasItem && hasStaticItems) canvasItem.requestPaint()
  }
  function imageLoader(source) {
    var index = imageSources.indexOf(source)
    if (index < 0) return null
    var gifIndex = gifSources.indexOf(source)
    return gifIndex >= 0 ? gifLoaders.itemAt(gifIndex) : staticLoaders.itemAt(staticSources.indexOf(source))
  }
  function particleExtent(particle) {
    var meta = itemMeta[particle.itemIndex]
    if (!meta || !meta.image) return host.overlaySize * 0.75 + 5
    var box = itemBoxes[particle.itemIndex]
    if (!box) return host.overlaySize * 0.75 + 5
    return Math.max(box.width, box.height) * 0.75 + 5
  }
  function markParticle(particle) {
    var canvas = canvasItem
    if (!particle || !canvas) return
    var meta = itemMeta[particle.itemIndex]
    // Glyphs and animated GIFs are scene-graph items, not canvas drawings.
    if (!meta || !meta.image || meta.gif) return
    var extent = particleExtent(particle)
    canvas.markDirty(Qt.rect(particle.x - extent, particle.y - extent, extent * 2, extent * 2))
  }
  function advanceParticles(delta) {
    var current = particles
    for (var i = 0; i < current.length; i++) markParticle(current[i])
    OverlayModel.advance(current, width, height, delta, host.overlaySpeed,
      host.overlayConfig.items.length, null, seasonalWindow.catchOptions)
    for (var j = 0; j < current.length; j++) markParticle(current[j])
    frameTick++
    syncParticleIndices()
  }
  onSourceKeyChanged: syncImageSources()
  onImageSourcesChanged: reloadCanvasImages()
  onItemMetaChanged: syncParticleIndices()
  onCanvasItemChanged: if (canvasItem && hasStaticItems) {
    reloadCanvasImages()
    canvasItem.requestPaint()
  }
  onWidthChanged: resetParticles()
  onHeightChanged: resetParticles()
  onLoaderRevisionChanged: if (canvasItem && hasStaticItems) canvasItem.requestPaint()
  Component.onCompleted: {
    syncImageSources()
    reloadCanvasImages()
    resetParticles()
  }
  Connections {
    target: host
    function onOverlayItemsKeyChanged() { seasonalWindow.resetParticles() }
    function onOverlayCountChanged() { seasonalWindow.resetParticles() }
    function onOverlaySizeChanged() {
      if (seasonalWindow.canvasItem && seasonalWindow.hasStaticItems)
        seasonalWindow.canvasItem.requestPaint()
    }
    function onOverlayOpacityChanged() {
      if (seasonalWindow.canvasItem && seasonalWindow.hasStaticItems)
        seasonalWindow.canvasItem.requestPaint()
    }
  }
  FrameAnimation {
    running: host.overlayEnabled && host.overlayCount > 0
        && host.overlayConfig.items.length > 0
        && seasonalWindow.visible && seasonalWindow.width > 0 && seasonalWindow.height > 0
    onTriggered: seasonalWindow.advanceParticles(frameTime)
  }
  // Only static images use the canvas; glyph and GIF-only overlays skip the
  // per-monitor framebuffer entirely.
  Loader {
    id: overlayCanvasLoader
    anchors.fill: parent
    active: seasonalWindow.hasStaticItems
    sourceComponent: Canvas {
      id: overlayCanvas
      anchors.fill: parent
      antialiasing: true
      renderTarget: Canvas.FramebufferObject
      renderStrategy: Canvas.Cooperative
      onImageLoaded: requestPaint()
      onPaint: function(region) {
        var ctx = getContext("2d")
        if (!ctx) return
        var dirty = region || Qt.rect(0, 0, width, height)
        ctx.clearRect(dirty.x, dirty.y, dirty.width, dirty.height)
        var i, particle, meta, box, extent, alpha
        for (i = 0; i < seasonalWindow.particles.length; i++) {
          particle = seasonalWindow.particles[i]
          meta = seasonalWindow.itemMeta[particle.itemIndex]
          if (!meta || !meta.image || meta.gif) continue
          box = seasonalWindow.itemBoxes[particle.itemIndex]
          if (!box) continue
          extent = Math.max(box.width, box.height) * 0.75 + 5
          if (particle.x + extent < dirty.x || particle.x - extent > dirty.x + dirty.width
              || particle.y + extent < dirty.y || particle.y - extent > dirty.y + dirty.height)
            continue
          if (!overlayCanvas.isImageLoaded(meta.source)) continue
          alpha = host.overlayOpacity
          if (particle.rest > 0)
            alpha *= Math.min(1, particle.rest / seasonalWindow.catchFade)
          if (alpha <= 0.001) continue
          ctx.globalAlpha = alpha
          ctx.save()
          ctx.translate(particle.x, particle.y)
          ctx.rotate(particle.angle)
          ctx.drawImage(meta.source, -box.width / 2, -box.height / 2, box.width, box.height)
          ctx.restore()
        }
      }
    }
  }
  // Only particles currently showing a GIF need a live texture snapshot;
  // the common case (emoji or static images) creates none of these delegates.
  Repeater {
    model: seasonalWindow.gifIndices
    delegate: ShaderEffectSource {
      required property var modelData
      readonly property int particleIndex: Number(modelData)
      readonly property var particle: seasonalWindow.particles[particleIndex]
      readonly property var meta: particle ? seasonalWindow.itemMeta[particle.itemIndex] : null
      readonly property string gifSource: meta && meta.gif ? meta.source : ""
      readonly property var gifImage: gifSource !== "" ? seasonalWindow.imageLoader(gifSource) : null
      readonly property var imageBox: particle
        ? (seasonalWindow.itemBoxes[particle.itemIndex] || { width: 0, height: 0 })
        : ({ width: 0, height: 0 })
      readonly property int tick: seasonalWindow.frameTick
      x: {
        if (tick < 0) return -10000
        return particle ? particle.x - width / 2 : -10000
      }
      y: {
        if (tick < 0) return -10000
        return particle ? particle.y - height / 2 : -10000
      }
      width: gifSource !== "" ? imageBox.width : 0
      height: gifSource !== "" ? imageBox.height : 0
      sourceItem: gifImage
      textureSize: Qt.size(Math.max(1, Math.ceil(width)), Math.max(1, Math.ceil(height)))
      live: true
      hideSource: true
      smooth: true
      visible: gifSource !== "" && gifImage && gifImage.status === Image.Ready
      opacity: {
        if (tick < 0) return 0
        var alpha = host.overlayOpacity
        if (particle && particle.rest > 0)
          alpha *= Math.min(1, particle.rest / seasonalWindow.catchFade)
        return alpha
      }
      rotation: {
        if (tick < 0) return 0
        return particle ? particle.angle * 180 / Math.PI : 0
      }
    }
  }
  // Likewise, image-only lists create no Text delegates at all.
  Repeater {
    model: seasonalWindow.glyphIndices
    delegate: Text {
      required property var modelData
      readonly property int particleIndex: Number(modelData)
      readonly property var particle: seasonalWindow.particles[particleIndex]
      readonly property var meta: particle ? seasonalWindow.itemMeta[particle.itemIndex] : null
      readonly property string glyph: {
        if (!particle || !meta || meta.image
            || particle.itemIndex < 0 || particle.itemIndex >= host.overlayConfig.items.length)
          return ""
        return String(host.overlayConfig.items[particle.itemIndex] || "")
      }
      readonly property int tick: seasonalWindow.frameTick
      x: {
        if (tick < 0) return -1000
        return particle ? particle.x - implicitWidth / 2 : -1000
      }
      y: {
        if (tick < 0) return -1000
        return particle ? particle.y - implicitHeight / 2 : -1000
      }
      text: visible ? glyph : ""
      textFormat: Text.PlainText
      visible: glyph !== ""
      color: host.overlayColor
      opacity: {
        if (tick < 0) return 0
        var alpha = host.overlayOpacity
        if (particle && particle.rest > 0)
          alpha *= Math.min(1, particle.rest / seasonalWindow.catchFade)
        return alpha
      }
      font.family: Style.font.family
      font.pixelSize: host.overlaySize
      rotation: {
        if (tick < 0) return 0
        return particle ? particle.angle * 180 / Math.PI : 0
      }
    }
  }
  Repeater {
    id: staticLoaders
    model: seasonalWindow.staticSources
    delegate: Image {
      required property var modelData
      source: modelData
      asynchronous: true
      visible: false
      onStatusChanged: {
        if (status === Image.Error) console.warn("OmaIsland: seasonal image failed to load")
        else if (status === Image.Ready) seasonalWindow.loaderRevision++
      }
      onSourceSizeChanged: seasonalWindow.loaderRevision++
    }
  }
  Repeater {
    id: gifLoaders
    model: seasonalWindow.gifSources
    delegate: AnimatedImage {
      required property var modelData
      x: -10000
      y: -10000
      width: implicitWidth
      height: implicitHeight
      source: modelData
      asynchronous: true
      playing: seasonalWindow.visible && seasonalWindow.gifIndices.length > 0
      smooth: true
      onStatusChanged: {
        if (status === Image.Error) console.warn("OmaIsland: seasonal GIF failed to load")
        else if (status === Image.Ready) seasonalWindow.loaderRevision++
      }
      onSourceSizeChanged: seasonalWindow.loaderRevision++
    }
  }
}
