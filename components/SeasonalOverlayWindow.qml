import QtQuick
import Quickshell
import Quickshell.Io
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
    return OverlayModel.catchSurfacesFromToplevels(
      Hyprland.toplevels ? Hyprland.toplevels.values : [], {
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
  readonly property bool snowAccumulationActive: host.overlayEnabled
    && host.overlayConfig.preset === "snow" && width > 0 && height > 0
  readonly property real snowMaxHeight: Math.min(height * 0.25, 120)
  readonly property real snowDepositAmount: Math.max(1.8, host.overlaySize * 0.14)
  readonly property int snowDiffusionRadius: Math.max(8, Math.round(host.overlaySize * 0.6))
  readonly property int snowBrushRadius: Math.max(24, Math.round(host.overlaySize * 1.4))
  property var snowHeightmap: []
  property real snowMaxDrawnHeight: 0
  property real lastCursorX: -1
  property real lastCursorY: -1
  property var particles: []
  property int frameTick: 0
  property int loaderRevision: 0
  // Particle indices that need a Text or ShaderEffectSource delegate. They
  // are updated imperatively and only reassigned when membership changes, so
  // the Repeaters are not rebuilt every animation frame.
  property var glyphIndices: []
  property var gifIndices: []
  readonly property var canvasItem: overlayCanvasLoader.item
  readonly property var snowCanvasItem: snowCanvasLoader.item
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
  function resetSnowHeightmap() {
    snowHeightmap = snowAccumulationActive ? OverlayModel.createSnowHeightmap(width) : []
    snowMaxDrawnHeight = 0
    if (snowCanvasItem) snowCanvasItem.requestPaint()
  }
  function markSnowDirty(minCol, maxCol) {
    var map = snowHeightmap
    if (!map || map.length === 0) return
    var peak = snowMaxDrawnHeight
    for (var i = minCol; i <= maxCol; i++) {
      if (map[i] > peak) peak = map[i]
    }
    if (peak > snowMaxDrawnHeight) snowMaxDrawnHeight = peak
    var canvas = snowCanvasItem
    if (!canvas || snowMaxDrawnHeight <= 0) return
    canvas.requestPaint()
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
    var opts = seasonalWindow.catchOptions
    if (seasonalWindow.snowAccumulationActive) {
      if (!snowHeightmap || snowHeightmap.length !== Math.ceil(width))
        snowHeightmap = OverlayModel.createSnowHeightmap(width)
      opts = {
        surfaces: opts ? opts.surfaces : null,
        settle: opts ? opts.settle : Math.max(2, Number(host.overlaySize) * 0.32),
        heightmap: snowHeightmap,
        snowDeposit: seasonalWindow.snowDepositAmount,
        maxSnowHeight: seasonalWindow.snowMaxHeight,
        snowRadius: seasonalWindow.snowDiffusionRadius,
        onSnowDirty: seasonalWindow.markSnowDirty
      }
    }
    OverlayModel.advance(current, width, height, delta, host.overlaySpeed,
      host.overlayConfig.items.length, null, opts)
    for (var j = 0; j < current.length; j++) markParticle(current[j])
    frameTick++
    syncParticleIndices()
  }
  onSourceKeyChanged: syncImageSources()
  onImageSourcesChanged: reloadCanvasImages()
  onItemMetaChanged: syncParticleIndices()
  onSnowAccumulationActiveChanged: resetSnowHeightmap()
  onSnowCanvasItemChanged: if (snowCanvasItem && snowAccumulationActive) snowCanvasItem.requestPaint()
  onCanvasItemChanged: if (canvasItem && hasStaticItems) {
    reloadCanvasImages()
    canvasItem.requestPaint()
  }
  onWidthChanged: {
    resetSnowHeightmap()
    resetParticles()
  }
  onHeightChanged: {
    resetSnowHeightmap()
    resetParticles()
  }
  onLoaderRevisionChanged: if (canvasItem && hasStaticItems) canvasItem.requestPaint()
  Component.onCompleted: {
    syncImageSources()
    reloadCanvasImages()
    resetSnowHeightmap()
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
      if (seasonalWindow.snowCanvasItem && seasonalWindow.snowAccumulationActive)
        seasonalWindow.snowCanvasItem.requestPaint()
    }
  }
  FrameAnimation {
    running: host.overlayEnabled && host.overlayCount > 0
        && host.overlayConfig.items.length > 0
        && seasonalWindow.visible && seasonalWindow.width > 0 && seasonalWindow.height > 0
    onTriggered: seasonalWindow.advanceParticles(frameTime)
  }
  Process {
    id: snowCursorProc
    command: ["hyprctl", "-j", "cursorpos"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!seasonalWindow.snowAccumulationActive || !seasonalWindow.overlayScreen
            || seasonalWindow.snowMaxDrawnHeight <= 0) return
        var px = NaN, py = NaN
        try { var pos = JSON.parse(text); px = Number(pos.x); py = Number(pos.y) } catch (e) { return }
        if (!isFinite(px) || !isFinite(py)) return
        var localX = px - (Number(seasonalWindow.overlayScreen.x) || 0)
        var localY = py - (Number(seasonalWindow.overlayScreen.y) || 0)
        var dx = seasonalWindow.lastCursorX >= 0 ? Math.abs(localX - seasonalWindow.lastCursorX) : 0
        seasonalWindow.lastCursorX = localX
        seasonalWindow.lastCursorY = localY
        if (localX < -20 || localX > seasonalWindow.width + 20
            || localY < 0 || localY > seasonalWindow.height) return
        var map = seasonalWindow.snowHeightmap
        if (!map || map.length === 0) return
        var col = Math.max(0, Math.min(map.length - 1, Math.round(localX)))
        var snowH = Math.max(0, Number(map[col]) || 0)
        if (snowH <= 0.5 || localY < seasonalWindow.height - snowH - 12) return
        var strength = Math.min(0.75, 0.35 + dx * 0.015)
        var res = OverlayModel.clearSnow(map, localX, seasonalWindow.snowBrushRadius,
          strength, seasonalWindow.snowMaxHeight)
        if (res && res.cleared > 0.01 && seasonalWindow.snowCanvasItem)
          seasonalWindow.snowCanvasItem.requestPaint()
      }
    }
  }
  Timer {
    id: snowCursorWatch
    interval: 55
    repeat: true
    running: seasonalWindow.snowAccumulationActive
      && seasonalWindow.snowMaxDrawnHeight > 0
      && seasonalWindow.visible && seasonalWindow.overlayScreen !== null
    onTriggered: if (!snowCursorProc.running) snowCursorProc.running = true
  }
  // Dedicated bottom-edge canvas for accumulated snow so moving particle
  // dirty rects never clip or re-antialias the snowbank every frame.
  Loader {
    id: snowCanvasLoader
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: Math.ceil(seasonalWindow.snowMaxHeight) + 16
    active: seasonalWindow.snowAccumulationActive
    sourceComponent: Canvas {
      id: snowCanvas
      anchors.fill: parent
      antialiasing: true
      renderTarget: Canvas.FramebufferObject
      renderStrategy: Canvas.Cooperative
      onPaint: {
        var ctx = getContext("2d")
        if (!ctx) return
        ctx.clearRect(0, 0, width, height)
        var map = seasonalWindow.snowHeightmap
        if (!map || map.length === 0 || seasonalWindow.snowMaxDrawnHeight <= 0) return
        ctx.save()
        ctx.beginPath()
        ctx.moveTo(0, height)
        for (var sx = 0; sx < map.length; sx++)
          ctx.lineTo(sx, height - map[sx])
        ctx.lineTo(map.length - 1, height)
        ctx.closePath()
        var grad = ctx.createLinearGradient(0, height - seasonalWindow.snowMaxHeight, 0, height)
        var baseColor = host.overlayColor
        grad.addColorStop(0, Qt.rgba(1, 1, 1, Math.min(1, host.overlayOpacity * 0.95)))
        grad.addColorStop(1, Qt.rgba(baseColor.r, baseColor.g, baseColor.b, Math.min(1, host.overlayOpacity * 0.85)))
        ctx.fillStyle = grad
        ctx.fill()
        ctx.restore()
      }
    }
  }
  // Only static images use the overlay particle canvas; glyph and GIF-only
  // overlays skip the per-monitor particle framebuffer entirely.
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
