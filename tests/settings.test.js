const test = require("node:test")
const assert = require("node:assert/strict")
const Settings = require("../Settings.js")

test("fills a bare entry from the cache after disable/re-enable", () => {
  const result = Settings.fill(
    { id: "io.github.tringuyen.island" },
    { lyrics: true, weather: true, opacity: 0.7 })
  assert.deepEqual(result.settings, { lyrics: true, weather: true, opacity: 0.7 })
  assert.deepEqual(result.cache, { lyrics: true, weather: true, opacity: 0.7 })
  assert.deepEqual(result.missing, { lyrics: true, weather: true, opacity: 0.7 })
})

test("an explicit entry value wins and updates the cache", () => {
  const result = Settings.fill(
    { id: "p", lyrics: false },
    { lyrics: true, weather: true })
  assert.deepEqual(result.settings, { lyrics: false, weather: true })
  assert.deepEqual(result.cache, { lyrics: false, weather: true })
  assert.deepEqual(result.missing, { weather: true })
})

test("a normal entry needs no cache and nothing written back", () => {
  const result = Settings.fill(
    { id: "p", lyrics: true, opacity: 0.5 },
    {})
  assert.deepEqual(result.settings, { lyrics: true, opacity: 0.5 })
  assert.deepEqual(result.cache, { lyrics: true, opacity: 0.5 })
  assert.equal(result.missing, null)
})

test("a complete entry with a matching cache writes nothing back", () => {
  const result = Settings.fill(
    { id: "p", lyrics: true },
    { lyrics: true })
  assert.deepEqual(result.settings, { lyrics: true })
  assert.equal(result.missing, null)
})

test("no entry (disabled) keeps the cache for the next enable", () => {
  const result = Settings.fill(null, { lyrics: true })
  assert.deepEqual(result.settings, {})
  assert.deepEqual(result.cache, { lyrics: true })
  assert.equal(result.missing, null)
})

test("ids are never settings and inputs are not mutated", () => {
  const entry = { id: "p", lyrics: true }
  const saved = { id: "ignored", weather: true }
  const result = Settings.fill(entry, saved)
  assert.deepEqual(entry, { id: "p", lyrics: true })
  assert.deepEqual(saved, { id: "ignored", weather: true })
  assert.deepEqual(result.settings, { lyrics: true, weather: true })
  assert.equal(result.cache.id, undefined)
})

test("merging one setting preserves custom overlay values and ignores ids", () => {
  const current = {
    id: "io.github.tringuyen.island",
    overlayPreset: "custom",
    overlayItems: ["/home/user/seasonal.gif", "✦"],
    overlayCount: 40,
    opacity: 0.8
  }
  const next = Settings.merge(current, { overlayCount: 65, id: "other.plugin" })
  assert.deepEqual(next, {
    overlayPreset: "custom",
    overlayItems: ["/home/user/seasonal.gif", "✦"],
    overlayCount: 65,
    opacity: 0.8
  })
  assert.equal(current.overlayCount, 40)
})

test("nested values survive the round trip", () => {
  const clocks = [{ label: "NYC", tz: "America/New_York" }]
  const first = Settings.fill({ id: "p", clocks }, {})
  const second = Settings.fill({ id: "p" }, first.cache)
  assert.deepEqual(second.settings, { clocks })
  assert.deepEqual(second.missing, { clocks })
})

test("non-records never become settings", () => {
  for (const value of [undefined, null, "x", 3, [], true]) {
    const result = Settings.fill(value, value)
    assert.deepEqual(result.settings, {})
    assert.deepEqual(result.cache, {})
    assert.equal(result.missing, null)
  }
})

test("lyrics are on unless the entry explicitly disables them", () => {
  assert.equal(Settings.lyricsEnabled({}), true)
  assert.equal(Settings.lyricsEnabled({ id: "p" }), true)
  assert.equal(Settings.lyricsEnabled({ lyrics: true }), true)
  assert.equal(Settings.lyricsEnabled({ lyrics: false }), false)
  for (const value of [undefined, null, "x", 3, [], true]) {
    assert.equal(Settings.lyricsEnabled(value), true)
  }
})

test("sprite is on unless explicitly disabled, like lyrics", () => {
  assert.equal(Settings.spriteEnabled({}), true)
  assert.equal(Settings.spriteEnabled({ sprite: true }), true)
  assert.equal(Settings.spriteEnabled({ sprite: false }), false)
  for (const value of [undefined, null, "x", 3, [], true]) {
    assert.equal(Settings.spriteEnabled(value), true)
  }
})

test("sprite sheet path only accepts a non-empty string", () => {
  assert.equal(Settings.spriteSheetPath({ spriteSheet: "~/sprites/cat.png" }), "~/sprites/cat.png")
  assert.equal(Settings.spriteSheetPath({ spriteSheet: "  assets/cat.png " }), "assets/cat.png")
  assert.equal(Settings.spriteSheetPath({}), "")
  assert.equal(Settings.spriteSheetPath({ spriteSheet: "" }), "")
  assert.equal(Settings.spriteSheetPath({ spriteSheet: "   " }), "")
  assert.equal(Settings.spriteSheetPath({ spriteSheet: 42 }), "")
  assert.equal(Settings.spriteSheetPath(null), "")
})

test("sprite frame count defaults to 4 and clamps to 1..32", () => {
  assert.equal(Settings.spriteFrameCount({}), 5)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: 1 }), 1)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: 6 }), 6)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: 24 }), 24)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: 0 }), 1)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: 99 }), 32)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: "3" }), 3)
  assert.equal(Settings.spriteFrameCount({ spriteFrames: "junk" }), 5)
  assert.equal(Settings.spriteFrameCount(null), 5)
})

test("sprite gap defaults to 4 and clamps to 0..10", () => {
  assert.equal(Settings.spriteGap({}), 4)
  assert.equal(Settings.spriteGap({ spriteGap: 0 }), 0)
  assert.equal(Settings.spriteGap({ spriteGap: 3 }), 3)
  assert.equal(Settings.spriteGap({ spriteGap: 10 }), 10)
  assert.equal(Settings.spriteGap({ spriteGap: 99 }), 10)
  assert.equal(Settings.spriteGap({ spriteGap: -5 }), 0)
  assert.equal(Settings.spriteGap({ spriteGap: "6" }), 6)
  assert.equal(Settings.spriteGap({ spriteGap: "junk" }), 4)
  assert.equal(Settings.spriteGap(null), 4)
})

test("album-art backdrop is on unless explicitly disabled", () => {
  assert.equal(Settings.artBackgroundEnabled({}), true)
  assert.equal(Settings.artBackgroundEnabled({ artBackground: true }), true)
  assert.equal(Settings.artBackgroundEnabled({ artBackground: false }), false)
  for (const value of [undefined, null, "x", 3, [], true]) {
    assert.equal(Settings.artBackgroundEnabled(value), true)
  }
})

test("screen choice defaults to primary and accepts the known modes", () => {
  assert.equal(Settings.screenChoice({}), "primary")
  assert.equal(Settings.screenChoice(null), "primary")
  assert.equal(Settings.screenChoice({ screen: "primary" }), "primary")
  assert.equal(Settings.screenChoice({ screen: "focused" }), "focused")
  assert.equal(Settings.screenChoice({ screen: " DP-3 " }), "DP-3")
  assert.equal(Settings.screenChoice({ screen: "HDMI-A-1" }), "HDMI-A-1")
})

test("an unusable screen choice falls back to primary", () => {
  assert.equal(Settings.screenChoice({ screen: "" }), "primary")
  assert.equal(Settings.screenChoice({ screen: "   " }), "primary")
  assert.equal(Settings.screenChoice({ screen: "DP 3" }), "primary")
  assert.equal(Settings.screenChoice({ screen: "DP-3; rm -rf" }), "primary")
  assert.equal(Settings.screenChoice({ screen: 42 }), "primary")
})
