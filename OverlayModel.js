// Bundled SVG artwork keeps the seasonal presets crisp and detailed instead
// of relying on system emoji glyphs. Paths resolve relative to Main.qml.
var presets = {
  snow: {
    items: ["assets/overlay/snowflake-stellar.svg", "assets/overlay/snowflake-dendrite.svg"],
    count: 40, speed: 1, size: 22, color: "#e8f4ff"
  },
  sakura: {
    items: ["assets/overlay/sakura-flower.svg", "assets/overlay/sakura-petal.svg"],
    count: 36, speed: 0.8, size: 22, color: "#ffc0d6"
  },
  halloween: {
    items: ["assets/overlay/halloween-pumpkin.svg", "assets/overlay/halloween-bat.svg"],
    count: 28, speed: 0.7, size: 26, color: "#ff9f43"
  },
  leaves: {
    items: ["assets/overlay/maple-leaf.svg", "assets/overlay/oak-leaf.svg"],
    count: 32, speed: 0.9, size: 24, color: "#e89b54"
  },
  hearts: {
    items: ["assets/overlay/heart-glossy.svg"],
    count: 32, speed: 0.8, size: 22, color: "#ff7eb6"
  },
  stars: {
    items: ["assets/overlay/sparkle-gold.svg"],
    count: 40, speed: 0.65, size: 20, color: "#ffe89a"
  }
}

// Maps month numbers (1..12) to seasonal presets.
var monthToPreset = {
  1: "snow",
  2: "hearts",
  3: "sakura",
  4: "sakura",
  5: "stars",
  6: "stars",
  7: "stars",
  8: "stars",
  9: "leaves",
  10: "halloween",
  11: "leaves",
  12: "snow"
}

function presetForMonth(month) {
  var m = Math.floor(Number(month))
  return monthToPreset[m] || "snow"
}

// Older versions used emoji for the presets; keep saved settings on the same
// preset when they still hold those untouched defaults.
var legacyPresetItems = {
  snow: [["❄️", "⛄"]],
  sakura: [["🌸"]],
  halloween: [["🎃"]],
  leaves: [["🍂"]],
  hearts: [["💖"]],
  stars: [["✨"]]
}

var imageExtension = /\.(?:png|gif|webp|svg|jpe?g)(?:[?#].*)?$/i

// Only a fraction of particles land on a window's top edge; the rest pass
// straight through so window borders never look like a solid wall. The screen
// floor always catches whatever reaches it.
var windowCatchRatio = 0.25

function isRecord(value) {
  return !!value && typeof value === "object" && !Array.isArray(value)
}

function isImageItem(value) {
  var item = String(value || "").trim()
  return item.indexOf("file://") === 0 || imageExtension.test(item)
}

function isGifItem(value) {
  var item = String(value || "").trim()
  return isImageItem(item) && /\.gif(?:[?#].*)?$/i.test(item)
}

function itemLabel(value) {
  var item = String(value || "").trim()
  if (!isImageItem(item)) return item
  var clean = item.replace(/[?#].*$/, "").replace(/\/+$/, "")
  var slash = clean.lastIndexOf("/")
  return slash >= 0 && slash < clean.length - 1 ? clean.slice(slash + 1) : item
}

function normalizeItem(value) {
  if (typeof value !== "string") return null
  var item = value.trim()
  if (item === "") return null
  if (/^[a-z][a-z0-9+.-]*:\/\//i.test(item) && item.indexOf("file://") !== 0) return null
  if (isImageItem(item)) return item.length <= 260 ? item : null
  return item.length <= 8 ? item : null
}

function parseItems(value) {
  if (!Array.isArray(value)) return []
  var items = []
  for (var i = 0; i < value.length && items.length < 12; i++) {
    var val = value[i]
    if (typeof val !== "string") continue
    var item = normalizeItem(val)
    if (item !== null) items.push(item)
  }
  if (value.length > 12) console.warn("OmaIsland: seasonal overlay supports at most 12 items; dropping excess items")
  return items
}

function clamp(value, min, max, fallback) {
  var number = Number(value)
  if (!isFinite(number)) return fallback
  return Math.max(min, Math.min(max, number))
}

function readConfig(value) {
  var record = isRecord(value) ? value : {}
  var presetName = typeof record.overlayPreset === "string" ? record.overlayPreset : "snow"
  if (presetName !== "custom" && !Object.prototype.hasOwnProperty.call(presets, presetName))
    presetName = "snow"
  var base = presets[presetName === "custom" ? "snow" : presetName]
  var items = Object.prototype.hasOwnProperty.call(record, "overlayItems")
    ? parseItems(record.overlayItems) : base.items.slice()
  // Validate items: ensure they are proper image/item strings; drop invalid silently
  if (!Array.isArray(items)) items = []
  if (presetName !== "custom" && !sameItems(items, base.items)) {
    // Untouched legacy emoji presets migrate to the bundled artwork on the
    // same preset; anything else is hand-edited and becomes its own custom
    // preset so the user's items are preserved.
    if (isLegacyPresetItems(presetName, items)) items = base.items.slice()
    else presetName = "custom"
  }
  return {
    enabled: record.overlay === true,
    auto: record.overlayAuto === true,
    preset: presetName,
    items: items,
    count: Math.round(clamp(record.overlayCount, 0, 200, base.count)),
    speed: clamp(record.overlaySpeed, 0.2, 3, base.speed),
    size: Math.round(clamp(record.overlaySize, 6, 96, base.size)),
    opacity: clamp(record.overlayOpacity, 0.1, 1, base.opacity !== undefined ? base.opacity : 0.8),
    catchEnabled: record.overlayCatch !== false
  }
}

function sameItems(left, right) {
  if (left.length !== right.length) return false
  for (var i = 0; i < left.length; i++) if (left[i] !== right[i]) return false
  return true
}

function isLegacyPresetItems(name, items) {
  var lists = legacyPresetItems[name]
  if (!lists) return false
  for (var i = 0; i < lists.length; i++) if (sameItems(items, lists[i])) return true
  return false
}

function presetSettings(name) {
  if (!Object.prototype.hasOwnProperty.call(presets, name)) return null
  var preset = presets[name]
  return {
    overlayPreset: name,
    overlayItems: preset.items.slice(),
    overlayCount: preset.count,
    overlaySpeed: preset.speed,
    overlaySize: preset.size
  }
}

function customSnapshot(value) {
  var config = readConfig(value)
  return {
    overlayCustomItems: config.items.slice(),
    overlayCustomCount: config.count,
    overlayCustomSpeed: config.speed,
    overlayCustomSize: config.size
  }
}

function customSettings(value) {
  var record = isRecord(value) ? value : {}
  var active = readConfig(record)
  var has = Object.prototype.hasOwnProperty
  // The first visit to Custom starts from whatever is on screen right now;
  // once saved custom values exist they are restored instead.
  return {
    overlayPreset: "custom",
    overlayItems: has.call(record, "overlayCustomItems")
      ? parseItems(record.overlayCustomItems) : active.items.slice(),
    overlayCount: Math.round(clamp(has.call(record, "overlayCustomCount")
      ? record.overlayCustomCount : active.count, 0, 200, active.count)),
    overlaySpeed: clamp(has.call(record, "overlayCustomSpeed")
      ? record.overlayCustomSpeed : active.speed, 0.2, 3, active.speed),
    overlaySize: Math.round(clamp(has.call(record, "overlayCustomSize")
      ? record.overlayCustomSize : active.size, 6, 96, active.size))
  }
}

function presetChanges(value, name, auto) {
  var changes = presetSettings(name)
  if (!changes) return null
  var record = isRecord(value) ? value : {}
  if (readConfig(record).preset === "custom") {
    Object.assign(changes, customSnapshot(value))
  } else {
    var customKeys = [
      "overlayCustomItems", "overlayCustomCount", "overlayCustomSpeed", "overlayCustomSize"
    ]
    for (var i = 0; i < customKeys.length; i++) {
      var key = customKeys[i]
      if (Object.prototype.hasOwnProperty.call(record, key))
        changes[key] = key === "overlayCustomItems" && Array.isArray(record[key])
          ? record[key].slice() : record[key]
    }
  }
  changes.overlayAuto = auto === true
  return changes
}

function customChanges(value) {
  var changes = customSettings(value)
  Object.assign(changes, customSnapshot(changes))
  changes.overlayAuto = false
  return changes
}

function sliderChanges(current, draft) {
  var base = readConfig(current)
  var changes = {}
  if (!isRecord(draft)) return changes
  if (draft.count !== undefined)
    changes.overlayCount = Math.round(clamp(draft.count, 0, 200, base.count))
  if (draft.speed !== undefined)
    changes.overlaySpeed = Math.round(clamp(draft.speed, 0.2, 3, base.speed) * 10) / 10
  if (draft.size !== undefined)
    changes.overlaySize = Math.round(clamp(draft.size, 6, 96, base.size))
  if (draft.opacity !== undefined)
    changes.overlayOpacity = Math.round(clamp(draft.opacity, 0.1, 1, base.opacity) * 100) / 100
  if (Object.keys(changes).length > 0) changes.overlayAuto = false
  return changes
}

function resetChanges() {
  var changes = presetSettings("snow")
  changes.overlayAuto = false
  changes.overlayOpacity = 0.8
  Object.assign(changes, {
    overlayCustomItems: presets.snow.items.slice(),
    overlayCustomCount: presets.snow.count,
    overlayCustomSpeed: presets.snow.speed,
    overlayCustomSize: presets.snow.size
  })
  return changes
}

function uniqueImages(items) {
  var out = []
  var seen = Object.create(null)
  var parsed = parseItems(items)
  for (var i = 0; i < parsed.length; i++) {
    if (!isImageItem(parsed[i]) || seen[parsed[i]]) continue
    seen[parsed[i]] = true
    out.push(parsed[i])
  }
  return out
}

function imageBox(size, sourceWidth, sourceHeight) {
  var height = Math.max(0, Number(size) || 0)
  var width = Number(sourceWidth)
  var sourceH = Number(sourceHeight)
  var aspect = width > 0 && sourceH > 0 ? width / sourceH : 1
  return { width: height * aspect, height: height }
}

function randomValue(random) {
  var value = typeof random === "function" ? Number(random()) : Math.random()
  if (!isFinite(value)) return 0.5
  return Math.max(0, Math.min(0.999999999, value))
}

// Horizontal landing surfaces on one screen: the top edge of every visible
// application window (tiled, floating or pinned) on that display's active or
// special workspace, plus the bottom edge of the screen. Coordinates in
// `view` are the screen's compositor layout rect; windows use global layout
// coordinates. Returns edges sorted from top to bottom.
function catchSurfaces(windows, view) {
  var v = isRecord(view) ? view : {}
  var width = Math.max(0, Number(v.width) || 0)
  var height = Math.max(0, Number(v.height) || 0)
  if (width <= 0 || height <= 0) return []
  var originX = Number(v.x) || 0
  var originY = Number(v.y) || 0
  var activeId = Number(v.activeWorkspaceId)
  var specialName = String(v.specialWorkspaceName || "")
  var monitorName = String(v.monitorName || "")
  var list = Array.isArray(windows) ? windows : []
  var out = []
  for (var i = 0; i < list.length; i++) {
    var win = list[i]
    if (!isRecord(win)) continue
    if (win.hidden === true || win.mapped === false || win.fullscreen === true) continue
    var wsId = Number(win.workspaceId)
    var wsName = String(win.workspaceName || "")
    // A visible special workspace covers the monitor's active workspace, so
    // only its windows (plus pinned ones) are on screen.
    var onActive = specialName === "" && isFinite(activeId) && wsId === activeId
    var onSpecial = specialName !== "" && wsName === specialName
    var pinnedHere = win.pinned === true && monitorName !== ""
      && String(win.monitorName || "") === monitorName
    if (!onActive && !onSpecial && !pinnedHere) continue
    var x = Number(win.x) - originX
    var y = Number(win.y) - originY
    var w = Number(win.w)
    var h = Number(win.h)
    if (!isFinite(x) || !isFinite(y) || !isFinite(w) || !isFinite(h)) continue
    if (w <= 0 || h <= 0) continue
    // A window whose top sits at or above the screen's top edge has no
    // visible shelf there; particles should keep falling over it instead of
    // piling along the spawn edge.
    if (y < 0 || y >= height) continue
    var left = Math.max(0, x)
    var right = Math.min(width, x + w)
    if (right <= left) continue
    out.push({ x: left, y: y, w: right - left, catchRatio: windowCatchRatio })
  }
  // The bottom edge of the screen catches everything that reaches it.
  out.push({ x: 0, y: height, w: width, catchRatio: 1 })
  out.sort(function(a, b) { return a.y - b.y })
  return out
}

// Flatten a Quickshell Hyprland toplevel (lastIpcObject + workspace/monitor
// models) into the plain window shape catchSurfaces() consumes. Pure so the
// mapping stays unit-testable without a running compositor.
function windowFromToplevel(toplevel) {
  if (!isRecord(toplevel)) return null
  var ipc = isRecord(toplevel.lastIpcObject) ? toplevel.lastIpcObject : {}
  // IPC geometry lists arrive as QML sequence objects, which are array-like
  // but not always Array.isArray-visible; read them by index like the
  // compositor helpers do instead of rejecting them.
  var at = ipc.at
  var size = ipc.size
  if (!at || !size) return null
  var x = Number(at[0])
  var y = Number(at[1])
  var w = Number(size[0])
  var h = Number(size[1])
  if (!isFinite(x) || !isFinite(y) || !isFinite(w) || !isFinite(h)) return null
  var ws = toplevel.workspace || ipc.workspace || null
  return {
    x: x, y: y, w: w, h: h,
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
  }
}

function catchSurfacesFromToplevels(toplevels, view) {
  var values = toplevels && typeof toplevels.length === "number" ? toplevels : []
  var windows = []
  for (var i = 0; i < values.length; i++) {
    var win = windowFromToplevel(values[i])
    if (win) windows.push(win)
  }
  return catchSurfaces(windows, view)
}

function spawn(width, height, count, items, random) {
  var w = Math.max(0, Number(width) || 0)
  var h = Math.max(0, Number(height) || 0)
  var total = Math.round(clamp(count, 0, 200, 0))
  var itemList = parseItems(items)
  var particles = []
  if (itemList.length === 0) return particles
  for (var i = 0; i < total; i++) {
    particles.push({
      x: randomValue(random) * w,
      y: randomValue(random) * h,
      vx: (randomValue(random) - 0.5) * 18,
      vy: 22 + randomValue(random) * 58,
      phase: randomValue(random) * Math.PI * 2,
      angle: randomValue(random) * Math.PI * 2,
      spin: (randomValue(random) - 0.5) * 1.8,
      itemIndex: Math.floor(randomValue(random) * itemList.length)
    })
  }
  return particles
}

function moveParticle(particle, w, h, dt, rate, items, random, options) {
  // A landed particle stays put for a beat, then fades (the paint layer reads
  // `rest`) and re-enters from the top like a freshly fallen one.
  var rest = Number(particle.rest) || 0
  if (rest > 0) {
    rest -= dt
    if (rest > 0) {
      particle.rest = rest
      return particle
    }
    delete particle.rest
    particle.x = randomValue(random) * w
    particle.y = -96
    particle.itemIndex = items > 0 ? Math.floor(randomValue(random) * items) : 0
    return particle
  }
  var vx = Number(particle.vx || 0)
  var vy = Number(particle.vy || 0)
  var spin = Number(particle.spin || 0)
  var x = Number(particle.x) + vx * dt + Math.sin(Number(particle.phase || 0)) * 7 * dt
  var y = Number(particle.y) + vy * dt * rate
  var phase = Number(particle.phase || 0) + dt * rate
  var angle = Number(particle.angle || 0) + spin * dt * rate
  var itemIndex = Math.max(0, Math.min(items - 1, Math.floor(Number(particle.itemIndex) || 0)))
  var surfaces = options && Array.isArray(options.surfaces) ? options.surfaces : null
  if (surfaces && surfaces.length > 0) {
    var settle = Number(options.settle)
    if (!isFinite(settle) || settle < 0) settle = 0
    var oldBottom = Number(particle.y) + settle
    var nextBottom = y + settle
    for (var s = 0; s < surfaces.length; s++) {
      var surface = surfaces[s]
      if (!surface) continue
      var surfaceY = Number(surface.y)
      if (!isFinite(surfaceY)) continue
      if (surfaceY <= settle) continue
      if (surfaceY < oldBottom) continue
      if (surfaceY > nextBottom) break
      var left = Number(surface.x)
      var surfaceW = Number(surface.w)
      if (!isFinite(left) || !isFinite(surfaceW) || surfaceW <= 0) continue
      if (x < left || x > left + surfaceW) continue
      var chance = surface.catchRatio === undefined
        ? 1 : clamp(surface.catchRatio, 0, 1, 1)
      if (chance < 1 && randomValue(random) >= chance) continue
      particle.x = x
      particle.y = surfaceY - settle
      particle.vx = vx
      particle.vy = vy
      particle.phase = phase
      particle.angle = angle
      particle.spin = spin
      particle.itemIndex = itemIndex
      particle.rest = 2.4 + randomValue(random) * 2.6
      return particle
    }
  }
  if (y > h + 96) {
    x = randomValue(random) * w
    y = -96
    itemIndex = items > 0 ? Math.floor(randomValue(random) * items) : 0
  } else if (x < -96) {
    x = w + 96
  } else if (x > w + 96) {
    x = -96
  }
  particle.x = x
  particle.y = y
  particle.vx = vx
  particle.vy = vy
  particle.phase = phase
  particle.angle = angle
  particle.spin = spin
  particle.itemIndex = itemIndex
}

function step(particles, width, height, deltaSeconds, speed, itemCount, random, options) {
  var w = Math.max(0, Number(width) || 0)
  var h = Math.max(0, Number(height) || 0)
  var dt = clamp(deltaSeconds, 0, 0.1, 0)
  var rate = clamp(speed, 0.2, 3, 1)
  var items = Math.max(0, Math.floor(Number(itemCount) || 0))
  var current = Array.isArray(particles) ? particles : []
  if (items === 0) return []
  var next = []
  for (var i = 0; i < current.length; i++) {
    var particle = current[i]
    if (!particle || typeof particle !== "object") continue
    var copy = {
      x: particle.x, y: particle.y, vx: particle.vx, vy: particle.vy,
      phase: particle.phase, angle: particle.angle, spin: particle.spin,
      itemIndex: particle.itemIndex
    }
    if (Number(particle.rest) > 0) copy.rest = particle.rest
    moveParticle(copy, w, h, dt, rate, items, random, options)
    next.push(copy)
  }
  return next
}

// Same motion as step(), but updates the particles in place so QML can keep
// its delegates and only advance a frame counter each tick.
function advance(particles, width, height, deltaSeconds, speed, itemCount, random, options) {
  if (!Array.isArray(particles)) return particles
  var w = Math.max(0, Number(width) || 0)
  var h = Math.max(0, Number(height) || 0)
  var dt = clamp(deltaSeconds, 0, 0.1, 0)
  var rate = clamp(speed, 0.2, 3, 1)
  var items = Math.max(0, Math.floor(Number(itemCount) || 0))
  if (items === 0) {
    particles.length = 0
    return particles
  }
  for (var i = 0; i < particles.length; i++) {
    var particle = particles[i]
    if (!particle || typeof particle !== "object") continue
    moveParticle(particle, w, h, dt, rate, items, random, options)
  }
  return particles
}

if (typeof module !== "undefined") {
  module.exports = {
    presets: presets,
    isImageItem: isImageItem,
    isGifItem: isGifItem,
    itemLabel: itemLabel,
    parseItems: parseItems,
    presetForMonth: presetForMonth,
    readConfig: readConfig,
    presetSettings: presetSettings,
    customSnapshot: customSnapshot,
    customSettings: customSettings,
    presetChanges: presetChanges,
    customChanges: customChanges,
    sliderChanges: sliderChanges,
    resetChanges: resetChanges,
    uniqueImages: uniqueImages,
    imageBox: imageBox,
    windowCatchRatio: windowCatchRatio,
    catchSurfaces: catchSurfaces,
    windowFromToplevel: windowFromToplevel,
    catchSurfacesFromToplevels: catchSurfacesFromToplevels,
    spawn: spawn,
    step: step,
    advance: advance
  }
}
