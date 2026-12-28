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
    if (y <= 0 || y >= height) continue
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

function createSnowHeightmap(width) {
  var len = Math.max(0, Math.ceil(Number(width) || 0))
  var map = new Array(len)
  for (var i = 0; i < len; i++) map[i] = 0
  return map
}

function smoothSnowRange(heightmap, startCol, endCol, passes, maxSlope) {
  if (!heightmap || typeof heightmap.length !== "number" || heightmap.length === 0) return null
  var len = heightmap.length
  var s = Math.max(0, Math.min(len - 1, Math.floor(Number(startCol) || 0)))
  var e = Math.max(s, Math.min(len - 1, Math.ceil(Number(endCol) || 0)))
  var iterations = Math.max(1, Math.min(12, Math.round(Number(passes) || 3)))
  var slope = Number(maxSlope)
  if (!isFinite(slope) || slope <= 0) slope = 1.1
  var diffusion = 0.35

  for (var p = 0; p < iterations; p++) {
    // Angle-of-repose relaxation prevents unnatural vertical spikes.
    for (var i = s; i < e; i++) {
      var diff = heightmap[i] - heightmap[i + 1]
      if (diff > slope) {
        var transfer = (diff - slope) * 0.5
        heightmap[i] -= transfer
        heightmap[i + 1] += transfer
      } else if (diff < -slope) {
        var transferBack = (-diff - slope) * 0.5
        heightmap[i] += transferBack
        heightmap[i + 1] -= transferBack
      }
    }
    for (var j = e - 1; j >= s; j--) {
      var diffRev = heightmap[j] - heightmap[j + 1]
      if (diffRev > slope) {
        var tRev = (diffRev - slope) * 0.5
        heightmap[j] -= tRev
        heightmap[j + 1] += tRev
      } else if (diffRev < -slope) {
        var tRevBack = (-diffRev - slope) * 0.5
        heightmap[j] += tRevBack
        heightmap[j + 1] -= tRevBack
      }
    }
    // Local Laplacian diffusion creates soft, rolling snowdrifts.
    if (e - s >= 2) {
      var prev = heightmap[s]
      if (s === 0) heightmap[0] = heightmap[0] + diffusion * 0.5 * (heightmap[1] - heightmap[0])
      for (var k = s + 1; k < e; k++) {
        var cur = heightmap[k]
        var avg = 0.5 * (prev + heightmap[k + 1])
        heightmap[k] = cur + diffusion * (avg - cur)
        prev = cur
      }
      if (e === len - 1) heightmap[e] = heightmap[e] + diffusion * 0.5 * (heightmap[e - 1] - heightmap[e])
    }
  }
  return { minCol: s, maxCol: e }
}

function depositSnow(heightmap, x, amount, maxHeight, radius) {
  if (!heightmap || typeof heightmap.length !== "number" || heightmap.length === 0) return null
  var len = heightmap.length
  var col = Math.max(0, Math.min(len - 1, Math.round(Number(x) || 0)))
  var add = Math.max(0, Number(amount) || 0)
  var cap = Number(maxHeight)
  if (!isFinite(cap) || cap <= 0) cap = 120
  var rad = Math.max(2, Math.min(32, Math.round(Number(radius) || 10)))

  heightmap[col] = Math.min(cap, Math.max(0, (Number(heightmap[col]) || 0) + add))
  var range = smoothSnowRange(heightmap, col - rad, col + rad, 3, 1.1)
  if (!range) return null
  for (var i = range.minCol; i <= range.maxCol; i++) {
    if (heightmap[i] > cap) heightmap[i] = cap
    else if (heightmap[i] < 0) heightmap[i] = 0
  }
  return range
}

function clearSnow(heightmap, x, radius, strength, maxHeight) {
  if (!heightmap || typeof heightmap.length !== "number" || heightmap.length === 0) return null
  var len = heightmap.length
  var col = Math.round(Number(x) || 0)
  var rad = Math.max(4, Math.min(80, Math.round(Number(radius) || 28)))
  if (col + rad < 0 || col - rad >= len) return null
  var str = clamp(strength, 0.05, 1, 0.55)
  var cap = Number(maxHeight)
  if (!isFinite(cap) || cap <= 0) cap = 120

  var s = Math.max(0, col - rad)
  var e = Math.min(len - 1, col + rad)
  var displaced = 0
  for (var i = s; i <= e; i++) {
    var d = Math.abs(i - col) / rad
    var weight = Math.pow(Math.max(0, 1 - d * d), 1.5)
    var cur = Math.max(0, Number(heightmap[i]) || 0)
    var removed = cur * str * weight
    if (removed > 0) {
      heightmap[i] = cur - removed
      displaced += removed
    }
  }
  if (displaced <= 0.01) return { minCol: s, maxCol: e, cleared: 0 }

  // Push a portion of cleared snow to the outer edges for a shovel/plow effect.
  var push = displaced * 0.35
  var leftCol = col - rad
  var rightCol = col + rad
  if (leftCol >= 0 && leftCol < len)
    heightmap[leftCol] = Math.min(cap, (Number(heightmap[leftCol]) || 0) + push * 0.5)
  if (rightCol >= 0 && rightCol < len)
    heightmap[rightCol] = Math.min(cap, (Number(heightmap[rightCol]) || 0) + push * 0.5)

  var range = smoothSnowRange(heightmap, col - rad - 6, col + rad + 6, 3, 1.1)
  if (!range) return { minCol: s, maxCol: e, cleared: displaced }
  for (var j = range.minCol; j <= range.maxCol; j++) {
    if (heightmap[j] > cap) heightmap[j] = cap
    else if (heightmap[j] < 0) heightmap[j] = 0
  }
  return { minCol: range.minCol, maxCol: range.maxCol, cleared: displaced }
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
  var heightmap = options && options.heightmap && typeof options.heightmap.length === "number"
    && options.heightmap.length > 0 ? options.heightmap : null
  var settle = options ? Number(options.settle) : 0
  if (!isFinite(settle) || settle < 0) settle = 0
  if (surfaces && surfaces.length > 0) {
    var oldBottom = Number(particle.y) + settle
    var nextBottom = y + settle
    for (var s = 0; s < surfaces.length; s++) {
      var surface = surfaces[s]
      if (!surface) continue
      var surfaceY = Number(surface.y)
      if (!isFinite(surfaceY)) continue
      if (heightmap && surfaceY >= h) continue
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
  if (heightmap && h > 0 && x >= 0 && x < w) {
    var col = Math.max(0, Math.min(heightmap.length - 1, Math.round(x)))
    var snowH = Math.max(0, Number(heightmap[col]) || 0)
    var snowY = h - snowH
    if (y + settle >= snowY) {
      var deposit = options && options.snowDeposit !== undefined ? Number(options.snowDeposit) : 2.5
      var maxSnow = options && options.maxSnowHeight !== undefined
        ? Number(options.maxSnowHeight) : Math.min(h * 0.25, 120)
      var radius = options && options.snowRadius !== undefined ? Number(options.snowRadius) : 12
      var dirty = depositSnow(heightmap, x, deposit, maxSnow, radius)
      if (dirty && options && typeof options.onSnowDirty === "function")
        options.onSnowDirty(dirty.minCol, dirty.maxCol)
      particle.x = randomValue(random) * w
      particle.y = -96
      particle.vx = vx
      particle.vy = vy
      particle.phase = phase
      particle.angle = angle
      particle.spin = spin
      particle.itemIndex = items > 0 ? Math.floor(randomValue(random) * items) : 0
      delete particle.rest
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
    createSnowHeightmap: createSnowHeightmap,
    smoothSnowRange: smoothSnowRange,
    depositSnow: depositSnow,
    clearSnow: clearSnow,
    spawn: spawn,
    step: step,
    advance: advance
  }
}
