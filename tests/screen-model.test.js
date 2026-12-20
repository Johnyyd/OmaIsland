const test = require("node:test")
const assert = require("node:assert/strict")
const Screen = require("../ScreenModel.js")

const DP4 = { name: "DP-4", x: 0, y: 0, width: 1920, height: 1080 }
const DP3 = { name: "DP-3", x: 1920, y: 0, width: 1366, height: 768 }

function monitor(name, x, y, extra) {
  return Object.assign({ name, x, y, focused: false, disabled: false }, extra)
}

const MONITORS = [
  monitor("DP-4", 0, 0, { focused: true }),
  monitor("DP-3", 1920, 0)
]

test("a single screen is the answer for every choice", () => {
  for (const choice of ["primary", "focused", "DP-3", "", undefined]) {
    assert.equal(Screen.pick([DP4], MONITORS, choice), DP4)
  }
})

test("primary is the monitor at the layout origin", () => {
  assert.equal(Screen.pick([DP3, DP4], MONITORS, "primary"), DP4)
  assert.equal(Screen.pick([DP3, DP4], MONITORS, undefined), DP4)
  assert.equal(Screen.pick([DP3, DP4], MONITORS, ""), DP4)
})

test("primary matches the screen through the Hyprland monitor", () => {
  // Screens whose x/y Qt has not caught up on still resolve by name.
  const lagging = [{ name: "DP-4", x: -1, y: -1, width: 1920, height: 1080 }, DP3]
  assert.equal(Screen.pick(lagging, MONITORS, "primary"), lagging[0])
})

test("primary falls back to the origin screen, then the first screen", () => {
  const offOrigin = [
    { name: "A", x: 100, y: 0, width: 800, height: 600 },
    { name: "B", x: 900, y: 0, width: 800, height: 600 }
  ]
  assert.equal(Screen.pick(offOrigin, [], "primary"), offOrigin[0])
  // No Hyprland monitor to consult: the screen at the origin still wins,
  // and with no screen there either the first one does.
  assert.equal(Screen.pick([DP3, DP4], [], "primary"), DP4)
  assert.equal(Screen.pick([DP3, { name: "C", x: 50, y: 50, width: 1, height: 1 }], [], "primary"), DP3)
})

test("a monitor disabled in Hyprland cannot be primary", () => {
  // Qt has not caught up on either screen's coordinates, so only the
  // Hyprland monitor decides: A sits at the origin, but while A is
  // disabled its screen is not picked and the first real screen wins.
  const lagA = { name: "A", x: -1, y: -1, width: 800, height: 600 }
  const lagB = { name: "B", x: -1, y: -1, width: 800, height: 600 }
  const enabled = [monitor("A", 0, 0), monitor("B", 900, 0)]
  const disabled = [monitor("A", 0, 0, { disabled: true }), monitor("B", 900, 0)]
  assert.equal(Screen.pick([lagB, lagA], enabled, "primary"), lagA)
  assert.equal(Screen.pick([lagB, lagA], disabled, "primary"), lagB)
})

test("focused follows the monitor with focus", () => {
  const focused3 = [monitor("DP-4", 0, 0), monitor("DP-3", 1920, 0, { focused: true })]
  assert.equal(Screen.pick([DP4, DP3], focused3, "focused"), DP3)
  assert.equal(Screen.pick([DP3, DP4], focused3, "focused"), DP3)
})

test("focused with no focused monitor falls back to primary", () => {
  const none = [monitor("DP-4", 0, 0), monitor("DP-3", 1920, 0)]
  assert.equal(Screen.pick([DP4, DP3], none, "focused"), DP4)
})

test("a named monitor pins the pill to it", () => {
  assert.equal(Screen.pick([DP4, DP3], MONITORS, "DP-3"), DP3)
  assert.equal(Screen.pick([DP3, DP4], MONITORS, "DP-4"), DP4)
})

test("a choice that matches nothing falls back to primary, never null", () => {
  assert.equal(Screen.pick([DP4, DP3], MONITORS, "HDMI-A-1"), DP4)
  assert.equal(Screen.pick([DP4, DP3], MONITORS, "gone"), DP4)
})

test("placeholder and zero-size screens never host the pill", () => {
  const fallback = { name: "FALLBACK", x: 0, y: 0, width: 1, height: 1 }
  const dead = { name: "DP-3", x: 1920, y: 0, width: 0, height: 0 }
  assert.equal(Screen.isReal(fallback), false)
  assert.equal(Screen.isReal(dead), false)
  assert.equal(Screen.pick([fallback, DP4], MONITORS, "primary"), DP4)
  assert.equal(Screen.pick([fallback, dead], MONITORS, "primary"), null)
  assert.equal(Screen.pick([], MONITORS, "primary"), null)
})

// Quickshell hands its lists over array-like: length and indexing work,
// Array.isArray says no (the same shape a delegate model returns). Reading
// them as if they were empty would drop the pill back to the default screen.
function arrayLike(items) {
  const box = { length: items.length }
  items.forEach((item, i) => { box[i] = item })
  return box
}

test("array-like lists from Quickshell are read like arrays", () => {
  const screens = arrayLike([DP4, DP3])
  const monitors = arrayLike(MONITORS)
  assert.equal(Array.isArray(screens), false)
  assert.equal(Screen.realScreens(screens).length, 2)
  assert.equal(Screen.pick(screens, monitors, "primary"), DP4)
  assert.equal(Screen.pick(screens, monitors, "focused"), DP4)
  assert.equal(Screen.pick(screens, monitors, "DP-3"), DP3)
  assert.equal(Screen.pick(arrayLike([DP4]), monitors, "focused"), DP4)
  assert.equal(Screen.primaryScreen(screens, monitors), DP4)
})

test("malformed input cannot throw", () => {
  assert.equal(Screen.pick(null, null, "primary"), null)
  assert.equal(Screen.pick(undefined, undefined, undefined), null)
  assert.equal(Screen.pick([null, DP4], [null], "primary"), DP4)
  assert.equal(Screen.pick("DP-4", 7, "primary"), null)
  assert.equal(Screen.primaryScreen([], []), null)
})
