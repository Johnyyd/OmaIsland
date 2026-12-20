// Which display the island (and its PiP boxes) live on. Pure so it can be
// tested with node; Main.qml passes Quickshell.screens and
// Hyprland.monitors.values straight in.
//
//   screens:  [{ name, x, y, width, height }]  — Quickshell.screens
//   monitors: [{ name, x, y, focused, ... }]   — Hyprland.monitors.values
//   choice:   "primary" (default), "focused", or a monitor name
//
// Hyprland has no explicit primary flag, so the primary is the active
// monitor at the layout origin (0,0), where the main display is laid out.

// Qt reports a placeholder output ("FALLBACK") while no real screen exists,
// and a zero-size screen is mid-teardown; neither can host the pill.
function isReal(screen) {
  if (!screen) return false
  if (String(screen.name || "") === "FALLBACK") return false
  return Number(screen.width) > 0 && Number(screen.height) > 0
}

// Quickshell hands its lists over array-like — length and indexing work,
// Array.isArray says no (the same shape a delegate model returns, which
// Main.qml already copies by index for the tray menu). Copy by index so
// every caller sees a real array, whatever shape the engine produced.
function asList(value) {
  if (Array.isArray(value)) return value
  if (!value || typeof value !== "object") return []
  var n = Number(value.length)
  if (!isFinite(n) || n <= 0) return []
  var out = []
  for (var i = 0; i < n; i++) out.push(value[i])
  return out
}

function realScreens(list) {
  var all = asList(list)
  var out = []
  for (var i = 0; i < all.length; i++) if (isReal(all[i])) out.push(all[i])
  return out
}

function screenByName(screens, name) {
  var n = String(name || "")
  if (n === "") return null
  for (var i = 0; i < screens.length; i++)
    if (String(screens[i].name || "") === n) return screens[i]
  return null
}

function monitorDisabled(monitor) {
  if (!monitor) return true
  if (monitor.disabled === true) return true
  var ipc = monitor.lastIpcObject
  return !!(ipc && ipc.disabled === true)
}

// The screen at the layout origin; the first real screen when none sits
// there (a mirrored pair, or a layout that starts off-origin).
function primaryScreen(screens, monitors) {
  var mons = asList(monitors)
  for (var i = 0; i < mons.length; i++) {
    var m = mons[i]
    if (!m || monitorDisabled(m)) continue
    if (Number(m.x) === 0 && Number(m.y) === 0) {
      var hit = screenByName(screens, m.name)
      if (hit) return hit
    }
  }
  for (var j = 0; j < screens.length; j++)
    if (Number(screens[j].x) === 0 && Number(screens[j].y) === 0) return screens[j]
  return screens.length > 0 ? screens[0] : null
}

// pick() answers "which screen does the pill render on". With a single
// display every choice is that display; with several, the choice decides,
// and a choice that no longer matches (a monitor unplugged, focus on a
// name the shell forgot) falls back to the primary rather than to null.
function pick(screens, monitors, choice) {
  var real = realScreens(screens)
  if (real.length === 0) return null
  if (real.length === 1) return real[0]

  var c = String(choice === undefined || choice === null ? "primary" : choice)
  var mons = asList(monitors)

  if (c === "focused") {
    for (var i = 0; i < mons.length; i++) {
      var m = mons[i]
      if (!m || !m.focused || monitorDisabled(m)) continue
      var onFocused = screenByName(real, m.name)
      if (onFocused) return onFocused
    }
    return primaryScreen(real, mons)
  }

  if (c !== "" && c !== "primary") {
    var named = screenByName(real, c)
    if (named) return named
  }
  return primaryScreen(real, mons)
}

if (typeof module !== "undefined") {
  module.exports = {
    isReal: isReal,
    realScreens: realScreens,
    screenByName: screenByName,
    primaryScreen: primaryScreen,
    pick: pick
  }
}
