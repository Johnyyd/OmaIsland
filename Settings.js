// Keeping this plugin's settings across a disable/re-enable. Omarchy drops a
// plugin's shell.json entry when it is disabled (PluginRegistry.setEnabled
// splices it out of plugins[]), so a re-enabled plugin comes back with a bare
// { id } entry: lyrics, weather, clocks and opacity are all gone. The island
// caches the last values it saw in its own state file and writes them back
// once the entry returns. Kept pure so it can be tested with node.

function isRecord(value) {
  return !!value && typeof value === "object" && !Array.isArray(value)
}

// Settings are the entry's keys without the id, which is never a setting.
function copy(value) {
  var out = {}
  if (!isRecord(value)) return out
  for (var key in value) {
    if (key === "id") continue
    out[key] = value[key]
  }
  return out
}

function merge(current, changes) {
  var out = copy(current)
  if (!isRecord(changes)) return out
  for (var key in changes) {
    if (key !== "id") out[key] = changes[key]
  }
  return out
}

function equal(a, b) {
  return JSON.stringify(a) === JSON.stringify(b)
}

// Live lyrics are on unless the entry explicitly turns them off. A new install
// and a bare entry left by a disable/re-enable both default to the fourth card.
function lyricsEnabled(value) {
  return !(isRecord(value) && value.lyrics === false)
}

// The idle sprite is on unless explicitly turned off, like lyrics.
function spriteEnabled(value) {
  return !(isRecord(value) && value.sprite === false)
}

// A custom sprite sheet path; empty means the bundled cat. Only a non-empty
// string counts — anything else falls back to the default sheet.
function spriteSheetPath(value) {
  if (!isRecord(value) || typeof value.spriteSheet !== "string") return ""
  return value.spriteSheet.trim()
}

// The screen the pill renders on: "primary" (the monitor at the layout
// origin) unless the entry says otherwise — "focused" follows the monitor
// with focus, a monitor name pins it to that output. Anything else falls
// back to "primary", so a typo or a monitor that was renamed cannot strand
// the pill on nothing.
function screenChoice(value) {
  if (!isRecord(value) || typeof value.screen !== "string") return "primary"
  var v = value.screen.trim()
  if (v === "" || v === "primary" || v === "focused") return v === "" ? "primary" : v
  // Monitor names are connector names (DP-3, HDMI-A-1): no spaces, and a
  // "desc:" match may carry punctuation but never whitespace.
  if (/^[A-Za-z0-9_.:-]+$/.test(v)) return v
  return "primary"
}

// Frame count of the sheet (frame 1 idle, 2..N the animation chain),
// clamped so a stray value cannot break the display width math.
function spriteFrameCount(value) {
  if (!isRecord(value)) return 5
  var n = Math.round(Number(value.spriteFrames))
  if (!isFinite(n)) return 5
  return Math.max(1, Math.min(32, n))
}

// The album-art backdrop is on unless the entry explicitly turns it off,
// like lyrics and the sprite.
function artBackgroundEnabled(value) {
  return !(isRecord(value) && value.artBackground === false)
}

// Vertical breathing room the sprite keeps above and below itself inside the
// capsule: the sheet shrinks by twice this many pixels so a little of the
// pill's height stays empty over and under it. Clamped to 0..10 so a stray
// value cannot swallow the slot (0 restores the old edge-to-edge sprite).
function spriteGap(value) {
  if (!isRecord(value)) return 4
  var n = Number(value.spriteGap)
  if (!isFinite(n)) return 4
  return Math.max(0, Math.min(10, Math.round(n)))
}

// fill(entry, saved) returns:
//   settings: what the island should use now. The entry's own keys win, so an
//             explicit "lyrics": false still turns lyrics off; keys the entry
//             lost are filled from the cache.
//   cache:    the cache with every key the entry explicitly carries, so edits
//             made by hand are remembered too.
//   missing:  the keys the entry is missing and the cache supplied, to write
//             back to shell.json; null when nothing was lost.
//
// A null entry means the plugin is disabled or not in shell.json: settings is
// empty, the cache is left alone for the next enable, and nothing is restored.
function fill(entry, saved) {
  var cache = copy(saved)
  var settings = copy(entry)
  var missing = null

  if (!isRecord(entry)) return { settings: settings, cache: cache, missing: missing }

  for (var key in settings) {
    if (!equal(cache[key], settings[key])) cache[key] = settings[key]
  }
  for (var cached in cache) {
    if (Object.prototype.hasOwnProperty.call(settings, cached)) continue
    settings[cached] = cache[cached]
    if (!missing) missing = {}
    missing[cached] = cache[cached]
  }

  return { settings: settings, cache: cache, missing: missing }
}

if (typeof module !== "undefined") {
  module.exports = { isRecord: isRecord, copy: copy, merge: merge, equal: equal, fill: fill, lyricsEnabled: lyricsEnabled, spriteEnabled: spriteEnabled, spriteSheetPath: spriteSheetPath, spriteFrameCount: spriteFrameCount, spriteGap: spriteGap, artBackgroundEnabled: artBackgroundEnabled, screenChoice: screenChoice }
}
