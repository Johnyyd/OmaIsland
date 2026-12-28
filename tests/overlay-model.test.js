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
    opacity: 0.8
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
