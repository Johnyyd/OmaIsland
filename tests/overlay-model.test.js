const test = require("node:test")
const assert = require("node:assert/strict")
const Overlay = require("../OverlayModel.js")
const SNOW_ITEMS = Overlay.presets.snow.items
const SAKURA_ITEMS = Overlay.presets.sakura.items

test("reads defaults and clamps flat shell settings", () => {
  assert.deepEqual(Overlay.readConfig({}), {
    enabled: false,
    auto: false,
    preset: "snow",
    items: SNOW_ITEMS,
    count: 40,
    speed: 1,
    size: 22,
    opacity: 0.8,
    catchEnabled: true
  })
  assert.deepEqual(
    (({ count, speed, size, opacity }) => ({ count, speed, size, opacity }))(
      Overlay.readConfig({
        overlayCount: 999,
        overlaySpeed: 0,
        overlaySize: -5,
        overlayOpacity: 2
      })
    ),
    { count: 200, speed: 0.2, size: 6, opacity: 1 }
  )
  assert.equal(Overlay.readConfig({ overlay: true, overlayAuto: true }).enabled, true)
  assert.equal(Overlay.readConfig({ overlayAuto: true }).auto, true)
  assert.equal(Overlay.readConfig({ overlayCatch: false }).catchEnabled, false)
  assert.equal(Overlay.readConfig({ overlayCatch: true }).catchEnabled, true)
})

test("reads edited slider values on the same preset without stale caching", () => {
  const base = { overlayPreset: "sakura", overlayItems: SAKURA_ITEMS }
  assert.equal(Overlay.readConfig(base).count, 36)
  assert.deepEqual(
    (({ count, speed, size, opacity }) => ({ count, speed, size, opacity }))(
      Overlay.readConfig({
        ...base,
        overlayCount: 88,
        overlaySpeed: 1.7,
        overlaySize: 30,
        overlayOpacity: 0.55
      })
    ),
    { count: 88, speed: 1.7, size: 30, opacity: 0.55 }
  )
  assert.equal(Overlay.readConfig(base).count, 36)
  assert.deepEqual(Overlay.readConfig(undefined).items, SNOW_ITEMS)
})

test("validates overlayItems and drops invalid entries silently", () => {
  // Invalid items (non-strings, too long, etc.) should be dropped
  var result = Overlay.readConfig({ overlayItems: [123, {}, "a".repeat(100), "/valid.gif"] })
  assert.deepEqual(result.items, ["/valid.gif"])
  // Custom preset should preserve whatever items remain
  assert.equal(Overlay.readConfig({ overlayPreset: "custom", overlayItems: [123, {}] }).preset, "custom")
})

test("maps each month to its seasonal preset", () => {
  assert.deepEqual(
    Array.from({ length: 12 }, (_, i) => Overlay.presetForMonth(i + 1)),
    ["snow", "hearts", "sakura", "sakura", "stars", "stars",
      "stars", "stars", "leaves", "halloween", "leaves", "snow"]
  )
  assert.equal(Overlay.presetForMonth(0), "snow")
  assert.equal(Overlay.presetForMonth(13), "snow")
})

test("monthToPreset maps all months correctly", () => {
  assert.equal(Overlay.presetForMonth(1), "snow")
  assert.equal(Overlay.presetForMonth(2), "hearts")
  assert.equal(Overlay.presetForMonth(3), "sakura")
  assert.equal(Overlay.presetForMonth(4), "sakura")
  assert.equal(Overlay.presetForMonth(5), "stars")
  assert.equal(Overlay.presetForMonth(8), "stars")
  assert.equal(Overlay.presetForMonth(9), "leaves")
  assert.equal(Overlay.presetForMonth(10), "halloween")
  assert.equal(Overlay.presetForMonth(11), "leaves")
  assert.equal(Overlay.presetForMonth(12), "snow")
  // Out of range should default to snow
  assert.equal(Overlay.presetForMonth(0), "snow")
  assert.equal(Overlay.presetForMonth(13), "snow")
  assert.equal(Overlay.presetForMonth(-1), "snow")
})

test("recognizes image paths and bounds custom items", () => {
  for (const extension of ["png", "gif", "webp", "svg", "jpg", "jpeg"]) {
    assert.equal(Overlay.isImageItem(`/tmp/particle.${extension}`), true)
  }
  assert.equal(Overlay.isImageItem("file:///tmp/particle"), true)
  assert.equal(Overlay.isImageItem("❄️"), false)
  assert.deepEqual(
    Overlay.parseItems([" snow ", "❄️", "/a.gif", "", "123456789", "x".repeat(261), "https://example.org/x.gif"]),
    ["snow", "❄️", "/a.gif"]
  )
  assert.equal(Overlay.parseItems(Array.from({ length: 15 }, (_, i) => String(i))).length, 12)
  assert.deepEqual(Overlay.parseItems("not-an-array"), [])
})

test("parseItems handles edge cases: empty, non-string, nested, nullish", () => {
  // Empty array
  assert.deepEqual(Overlay.parseItems([]), [])
  // Non-array inputs
  assert.deepEqual(Overlay.parseItems(""), [])
  assert.deepEqual(Overlay.parseItems(null), [])
  assert.deepEqual(Overlay.parseItems(undefined), [])
  assert.deepEqual(Overlay.parseItems(123), [])
  assert.deepEqual(Overlay.parseItems({}), [])
  // Array containing non-string values
  assert.deepEqual(Overlay.parseItems([{}]), [])
  assert.deepEqual(Overlay.parseItems([["nested"]]), [])
  assert.deepEqual(Overlay.parseItems([null, undefined, "valid.gif"]), ["valid.gif"])
  // Whitespace-only strings
  assert.deepEqual(Overlay.parseItems(["   "]), [])
  // Mixed valid/invalid
  assert.deepEqual(
    Overlay.parseItems(["snow", {}, ["bad"], "", "❄️", null]),
    ["snow", "❄️"]
  )
})

test("marks hand-edited items as custom and deduplicates image sources", () => {
  assert.equal(Overlay.readConfig({ overlayItems: ["🍁"] }).preset, "custom")
  assert.deepEqual(
    Overlay.uniqueImages(["/a.gif", "❄️", "/a.gif", "file:///b.png"]),
    ["/a.gif", "file:///b.png"]
  )
  assert.deepEqual(Overlay.presetSettings("sakura"), {
    overlayPreset: "sakura",
    overlayItems: SAKURA_ITEMS,
    overlayCount: 36,
    overlaySpeed: 0.8,
    overlaySize: 22
  })
  assert.equal(Overlay.presetSettings("unknown"), null)
})

test("preset artwork is bundled and legacy emoji presets migrate", () => {
  for (const name of Object.keys(Overlay.presets)) {
    for (const item of Overlay.presets[name].items) {
      assert.equal(Overlay.isImageItem(item), true)
      assert.equal(Overlay.isGifItem(item), false)
      assert.match(item, /^assets\/overlay\/.+\.svg$/)
    }
  }
  assert.deepEqual(Overlay.readConfig({ overlayPreset: "snow", overlayItems: ["❄️", "⛄"] }).items,
    SNOW_ITEMS)
  assert.equal(Overlay.readConfig({ overlayPreset: "snow", overlayItems: ["❄️", "⛄"] }).preset, "snow")
  assert.equal(Overlay.readConfig({ overlayPreset: "snow", overlayItems: ["🍁"] }).preset, "custom")
})

test("switching presets snapshots and restores custom items and slider values", () => {
  const custom = {
    overlayPreset: "custom",
    overlayItems: ["/home/user/seasonal.gif", "✦"],
    overlayCount: 73,
    overlaySpeed: 1.4,
    overlaySize: 31
  }
  const snow = Overlay.presetChanges(custom, "snow", false)
  assert.deepEqual(
    (({ overlayItems, overlayCount, overlaySpeed, overlaySize }) =>
      ({ overlayItems, overlayCount, overlaySpeed, overlaySize }))(snow),
    { overlayItems: SNOW_ITEMS, overlayCount: 40, overlaySpeed: 1, overlaySize: 22 }
  )
  assert.deepEqual(Overlay.customSettings(snow), {
    overlayPreset: "custom",
    overlayItems: ["/home/user/seasonal.gif", "✦"],
    overlayCount: 73,
    overlaySpeed: 1.4,
    overlaySize: 31
  })
  assert.deepEqual(Overlay.customChanges(snow), {
    overlayPreset: "custom",
    overlayItems: ["/home/user/seasonal.gif", "✦"],
    overlayCount: 73,
    overlaySpeed: 1.4,
    overlaySize: 31,
    overlayCustomItems: ["/home/user/seasonal.gif", "✦"],
    overlayCustomCount: 73,
    overlayCustomSpeed: 1.4,
    overlayCustomSize: 31,
    overlayAuto: false
  })
  assert.deepEqual(Overlay.presetChanges(snow, "sakura", false).overlayCustomItems,
    ["/home/user/seasonal.gif", "✦"])
  assert.deepEqual(Overlay.presetChanges(custom, "unknown", false), null)
})

test("recognizes GIFs and labels image entries by file name", () => {
  assert.equal(Overlay.isGifItem("cat.gif"), true)
  assert.equal(Overlay.isGifItem("/tmp/CAT.GIF?raw=1"), true)
  assert.equal(Overlay.isGifItem("/tmp/cat.png"), false)
  assert.equal(Overlay.isGifItem("❄️"), false)
  assert.equal(Overlay.itemLabel("/home/user/Pictures/seasonal.gif"), "seasonal.gif")
  assert.equal(Overlay.itemLabel("file:///tmp/cat%20one.webp"), "cat%20one.webp")
  assert.equal(Overlay.itemLabel("❄️"), "❄️")
})

test("first Custom visit starts from the active look, saved Custom wins later", () => {
  const fresh = {
    overlayPreset: "sakura",
    overlayItems: SAKURA_ITEMS,
    overlayCount: 36,
    overlaySpeed: 0.8,
    overlaySize: 22
  }
  assert.deepEqual(Overlay.customSettings(fresh), {
    overlayPreset: "custom",
    overlayItems: SAKURA_ITEMS,
    overlayCount: 36,
    overlaySpeed: 0.8,
    overlaySize: 22
  })
  const tuned = {
    overlayPreset: "snow",
    overlayCount: 80,
    overlaySpeed: 1.5,
    overlaySize: 26
  }
  assert.deepEqual(Overlay.customSettings(tuned), {
    overlayPreset: "custom",
    overlayItems: SNOW_ITEMS,
    overlayCount: 80,
    overlaySpeed: 1.5,
    overlaySize: 26
  })
  assert.deepEqual(Overlay.customChanges(tuned), {
    overlayPreset: "custom",
    overlayItems: SNOW_ITEMS,
    overlayCount: 80,
    overlaySpeed: 1.5,
    overlaySize: 26,
    overlayCustomItems: SNOW_ITEMS,
    overlayCustomCount: 80,
    overlayCustomSpeed: 1.5,
    overlayCustomSize: 26,
    overlayAuto: false
  })
})

test("editing sliders clamps values and leaves Auto mode", () => {
  assert.deepEqual(
    Overlay.sliderChanges(
      { overlayAuto: true, overlayOpacity: 0.8 },
      { count: 55, speed: 1.234, size: 23, opacity: 0.456 }
    ),
    {
      overlayCount: 55,
      overlaySpeed: 1.2,
      overlaySize: 23,
      overlayOpacity: 0.46,
      overlayAuto: false
    }
  )
  assert.deepEqual(Overlay.sliderChanges({}, {}), {})
  assert.deepEqual(
    Overlay.sliderChanges({}, { count: 999, speed: 0, size: -5, opacity: 9 }),
    {
      overlayCount: 200,
      overlaySpeed: 0.2,
      overlaySize: 6,
      overlayOpacity: 1,
      overlayAuto: false
    }
  )
})

test("reset restores the snow defaults and clears Auto", () => {
  assert.deepEqual(Overlay.resetChanges(), {
    overlayPreset: "snow",
    overlayItems: SNOW_ITEMS,
    overlayCount: 40,
    overlaySpeed: 1,
    overlaySize: 22,
    overlayAuto: false,
    overlayOpacity: 0.8,
    overlayCustomItems: SNOW_ITEMS,
    overlayCustomCount: 40,
    overlayCustomSpeed: 1,
    overlayCustomSize: 22
  })
})

test("advance mutates particles in place like step", () => {
  const random = () => {
    let seed = 12345
    return () => {
      seed = (seed * 1103515245 + 12345) % 2147483648
      return seed / 2147483648
    }
  }
  const spawnRandom = random()
  const stepRandom = random()
  const advanceRandom = random()
  const original = Overlay.spawn(400, 300, 6, ["❄️", "/tmp/cat.gif"], spawnRandom)
  const copy = original.map(particle => ({ ...particle }))
  const expected = Overlay.step(copy, 400, 300, 0.016, 1.2, 2, stepRandom)
  const advanced = Overlay.advance(original, 400, 300, 0.016, 1.2, 2, advanceRandom)
  assert.equal(advanced, original)
  assert.deepEqual(original, expected)
  assert.deepEqual(Overlay.advance([{ x: 0, y: 0, vx: 0, vy: 0 }], 400, 300, 0.016, 1, 0, () => 0.5), [])
})

test("keeps image height shared and preserves its aspect ratio", () => {
  assert.deepEqual(Overlay.imageBox(18, 320, 160), { width: 36, height: 18 })
  assert.deepEqual(Overlay.imageBox(24, 0, 0), { width: 24, height: 24 })
})

test("spawns deterministic particles and steps their motion", () => {
  const values = [0.25, 0.5, 0.1, 0.5, 0.75, 0.5, 0.2, 0.9]
  let i = 0
  const random = () => values[i++ % values.length]
  const particles = Overlay.spawn(200, 100, 1, ["❄️", "🌸"], random)
  assert.deepEqual(particles, [{
    x: 50,
    y: 50,
    vx: -7.2,
    vy: 51,
    phase: Math.PI * 1.5,
    angle: Math.PI,
    spin: -0.54,
    itemIndex: 1
  }])
  const moved = Overlay.step(particles, 200, 100, 0.1, 1, 2, () => 0.5)
  assert.equal(moved.length, 1)
  assert.ok(moved[0].y > particles[0].y)
  assert.ok(moved[0].x < particles[0].x)
  assert.notEqual(moved[0].angle, particles[0].angle)
})

test("respawns particles below the screen and handles empty inputs", () => {
  const fallen = [{
    x: 10, y: 200, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0
  }]
  const respawned = Overlay.step(fallen, 100, 100, 0.1, 1, 2, () => 0.75)
  assert.equal(respawned[0].x, 75)
  assert.equal(respawned[0].y, -96)
  assert.equal(respawned[0].itemIndex, 1)
  assert.deepEqual(Overlay.spawn(100, 100, 10, [], () => 0), [])
  assert.deepEqual(Overlay.step(fallen, 100, 100, 0.1, 1, 0, () => 0), [])
})

test("builds landing edges for visible windows, floating windows and the screen floor", () => {
  const windows = [
    { x: 110, y: 30, w: 80, h: 60, workspaceId: 2, workspaceName: "2", monitorName: "DP-1", floating: false },
    { x: 140, y: 50, w: 40, h: 30, workspaceId: 2, workspaceName: "2", monitorName: "DP-1", floating: true },
    { x: 0, y: 60, w: 300, h: 20, workspaceId: 3, workspaceName: "3", monitorName: "DP-1" },
    { x: 100, y: 10, w: 200, h: 100, workspaceId: 2, workspaceName: "2", monitorName: "DP-1" },
    { x: 100, y: 40, w: 200, h: 100, workspaceId: 2, workspaceName: "2", monitorName: "DP-1", fullscreen: true },
    { x: 120, y: 35, w: 50, h: 20, workspaceId: 2, workspaceName: "2", monitorName: "DP-1", hidden: true },
    { x: 250, y: 40, w: 50, h: 40, workspaceId: 7, workspaceName: "7", monitorName: "DP-1", pinned: true },
    { x: 250, y: 45, w: 50, h: 40, workspaceId: 7, workspaceName: "7", monitorName: "HDMI-A-1", pinned: true },
    { x: 120, y: 80, w: 60, h: 20, workspaceId: 99, workspaceName: "special:scratch", monitorName: "DP-1" },
    { x: 60, y: 65, w: 80, h: 30, workspaceId: 2, workspaceName: "2", monitorName: "DP-1" }
  ]
  const view = {
    x: 100, y: 10, width: 200, height: 120,
    activeWorkspaceId: 2, specialWorkspaceName: "", monitorName: "DP-1"
  }
  assert.deepEqual(Overlay.catchSurfaces(windows, view), [
    { x: 10, y: 20, w: 80, catchRatio: 0.25 },
    { x: 150, y: 30, w: 50, catchRatio: 0.25 },
    { x: 40, y: 40, w: 40, catchRatio: 0.25 },
    { x: 0, y: 55, w: 40, catchRatio: 0.25 },
    { x: 0, y: 120, w: 200, catchRatio: 1 }
  ])
  // A visible special workspace covers the active one: only its windows
  // (and pinned windows on this monitor) remain catchable.
  assert.deepEqual(Overlay.catchSurfaces(windows, {
    ...view, specialWorkspaceName: "special:scratch"
  }), [
    { x: 150, y: 30, w: 50, catchRatio: 0.25 },
    { x: 20, y: 70, w: 60, catchRatio: 0.25 },
    { x: 0, y: 120, w: 200, catchRatio: 1 }
  ])
  assert.deepEqual(Overlay.catchSurfaces(windows, { width: 0, height: 100 }), [])
})

test("maps Hyprland toplevels and IPC fields into landing edges", () => {
  assert.equal(Overlay.windowFromToplevel(null), null)
  assert.equal(Overlay.windowFromToplevel({ lastIpcObject: { at: [1, 2] } }), null)
  assert.deepEqual(Overlay.windowFromToplevel({
    lastIpcObject: {
      at: [150, 40], size: [100, 60], floating: true,
      pinned: true, hidden: false, fullscreen: 1
    },
    workspace: { id: 2, name: "2" },
    monitor: { name: "DP-1" }
  }), {
    x: 150, y: 40, w: 100, h: 60,
    workspaceId: 2, workspaceName: "2", monitorName: "DP-1",
    pinned: true, hidden: false, mapped: true, fullscreen: false
  })
  // Bit 2 is true fullscreen; bit 1 only means maximized.
  assert.equal(Overlay.windowFromToplevel({
    lastIpcObject: { at: [0, 0], size: [10, 10], fullscreen: 2 }
  }).fullscreen, true)
  assert.equal(Overlay.windowFromToplevel({
    lastIpcObject: { at: [0, 0], size: [10, 10], fullscreen: 0 }
  }).mapped, true)
  // Hyprland's IPC lists can surface as sequence objects rather than JS
  // Arrays through QML; both must map.
  const atLike = { 0: 150, 1: 40, length: 2 }
  const sizeLike = { 0: 100, 1: 60, length: 2 }
  assert.equal(Array.isArray(atLike), false)
  assert.deepEqual(Overlay.windowFromToplevel({
    lastIpcObject: { at: atLike, size: sizeLike, floating: true },
    workspace: { id: 2, name: "2" },
    monitor: { name: "DP-1" }
  }), {
    x: 150, y: 40, w: 100, h: 60,
    workspaceId: 2, workspaceName: "2", monitorName: "DP-1",
    pinned: false, hidden: false, mapped: true, fullscreen: false
  })
  assert.equal(Overlay.windowFromToplevel({
    lastIpcObject: { at: { 0: 1 }, size: sizeLike }
  }), null)

  const toplevels = [
    { lastIpcObject: { at: [150, 40], size: [100, 60], floating: true },
      workspace: { id: 2, name: "2" }, monitor: { name: "DP-1" } },
    { lastIpcObject: { at: [160, 20], size: [80, 50], fullscreen: 1 },
      workspace: { id: 2, name: "2" }, monitor: { name: "DP-1" } },
    { lastIpcObject: { at: [200, 30], size: [80, 50], fullscreen: 2 },
      workspace: { id: 2, name: "2" }, monitor: { name: "DP-1" } },
    { lastIpcObject: { at: [180, 50], size: [20, 20], hidden: true },
      workspace: { id: 2, name: "2" }, monitor: { name: "DP-1" } },
    { lastIpcObject: { at: [170, 60], size: [180, 40], pinned: true,
        workspace: { id: 7, name: "7" } },
      monitor: { name: "DP-1" } },
    null,
    { lastIpcObject: { at: [1] } }
  ]
  const view = {
    x: 100, y: 10, width: 200, height: 120,
    activeWorkspaceId: 2, monitorName: "DP-1"
  }
  assert.deepEqual(Overlay.catchSurfacesFromToplevels(toplevels, view), [
    { x: 60, y: 10, w: 80, catchRatio: 0.25 },
    { x: 50, y: 30, w: 100, catchRatio: 0.25 },
    { x: 70, y: 50, w: 130, catchRatio: 0.25 },
    { x: 0, y: 120, w: 200, catchRatio: 1 }
  ])
  assert.deepEqual(Overlay.catchSurfacesFromToplevels(null, view), [
    { x: 0, y: 120, w: 200, catchRatio: 1 }
  ])
})

test("most particles pass through window tops while the floor always catches", () => {
  assert.equal(Overlay.windowCatchRatio, 0.25)
  const surfaces = [
    { x: 0, y: 40, w: 100, catchRatio: 0.25 },
    { x: 0, y: 100, w: 100, catchRatio: 1 }
  ]
  const options = { surfaces, settle: 5 }
  const passing = [
    { x: 10, y: 30, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(passing, 100, 100, 0.1, 1, 1, () => 0.75, options)
  assert.equal(passing[0].y, 40)
  assert.equal(passing[0].rest, undefined)
  const landing = [
    { x: 10, y: 30, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(landing, 100, 100, 0.1, 1, 1, () => 0.1, options)
  assert.equal(landing[0].y, 35)
  assert.ok(landing[0].rest > 0)
  const floor = [
    { x: 10, y: 90, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(floor, 100, 100, 0.1, 1, 1, () => 0.99, options)
  assert.equal(floor[0].y, 95)
  assert.ok(floor[0].rest > 0)
})

test("particles land on window tops and the screen floor, rest, then respawn", () => {
  const surfaces = [
    { x: 50, y: 40, w: 100 },
    { x: 0, y: 100, w: 200 }
  ]
  const options = { surfaces, settle: 5 }
  const random = () => 0.75
  const particles = [
    { x: 80, y: 30, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(particles, 200, 100, 0.1, 1, 2, random, options)
  assert.equal(particles[0].y, 35)
  assert.equal(particles[0].x, 80)
  assert.equal(particles[0].rest, 2.4 + 0.75 * 2.6)
  const rest = particles[0].rest
  Overlay.advance(particles, 200, 100, 0.1, 1, 2, random, options)
  assert.equal(particles[0].y, 35)
  assert.equal(particles[0].rest, rest - 0.1)

  const resting = [
    { x: 80, y: 35, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0, rest: 0.05 }
  ]
  Overlay.advance(resting, 200, 100, 0.1, 1, 2, random, options)
  assert.equal(resting[0].y, -96)
  assert.equal(resting[0].x, 150)
  assert.equal(resting[0].itemIndex, 1)
  assert.equal(resting[0].rest, undefined)

  const faller = [
    { x: 10, y: 90, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(faller, 200, 100, 0.1, 1, 2, () => 0.5, options)
  assert.equal(faller[0].y, 95)
  assert.ok(faller[0].rest > 0)
})

test("snow heightmap deposits thickness and diffuses smoothly into neighbors", () => {
  const map = Overlay.createSnowHeightmap(50)
  assert.equal(map.length, 50)
  assert.ok(map.every(v => v === 0))

  const dirty = Overlay.depositSnow(map, 25, 6, 30, 6)
  assert.deepEqual(dirty, { minCol: 19, maxCol: 31 })
  // Peak at impact column and smooth diffusion to adjacent columns.
  assert.ok(map[25] > 0)
  assert.ok(map[24] > 0 && map[26] > 0)
  assert.ok(map[25] >= map[24] && map[24] >= map[23])
  // Total snow is conserved across the smoothed region.
  const sum = map.reduce((acc, v) => acc + v, 0)
  assert.ok(Math.abs(sum - 6) < 0.01)
  // Respects maxHeight cap.
  for (let i = 0; i < 40; i++) Overlay.depositSnow(map, 25, 5, 10, 6)
  assert.ok(map.every(v => v <= 10))
})

test("falling snow particles accumulate on the 1D heightmap and respawn", () => {
  const heightmap = Overlay.createSnowHeightmap(100)
  heightmap[50] = 15
  let dirtyCall = null
  const particles = [
    { x: 50, y: 80, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  Overlay.advance(particles, 100, 100, 0.1, 1, 1, () => 0.25, {
    surfaces: [{ x: 0, y: 100, w: 100, catchRatio: 1 }],
    settle: 2,
    heightmap,
    snowDeposit: 4,
    maxSnowHeight: 40,
    snowRadius: 5,
    onSnowDirty: (minCol, maxCol) => { dirtyCall = { minCol, maxCol } }
  })
  // Particle touched height - heightmap[50] (85) -> deposited & respawned.
  assert.equal(particles[0].y, -96)
  assert.equal(particles[0].x, 25)
  assert.deepEqual(dirtyCall, { minCol: 45, maxCol: 55 })
  assert.ok(heightmap[50] > 15 || heightmap[49] > 0)
})

test("off-screen snowflakes do not pile up into corner triangles and clearSnow parts snow", () => {
  const heightmap = Overlay.createSnowHeightmap(100)
  const offLeft = [
    { x: -30, y: 95, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  const offRight = [
    { x: 130, y: 95, vx: 0, vy: 100, phase: 0, angle: 0, spin: 0, itemIndex: 0 }
  ]
  const opts = { settle: 2, heightmap, snowDeposit: 5, maxSnowHeight: 40, snowRadius: 6 }
  Overlay.advance(offLeft, 100, 100, 0.1, 1, 1, () => 0.5, opts)
  Overlay.advance(offRight, 100, 100, 0.1, 1, 1, () => 0.5, opts)
  assert.equal(heightmap[0], 0)
  assert.equal(heightmap[99], 0)

  for (let i = 30; i <= 70; i++) heightmap[i] = 20
  const res = Overlay.clearSnow(heightmap, 50, 10, 0.6, 40)
  assert.ok(res && res.cleared > 0)
  assert.ok(heightmap[50] < 12)
  assert.ok(heightmap[38] > 20 || heightmap[40] > 20)
  assert.ok(heightmap[60] > 20 || heightmap[62] > 20)
})
