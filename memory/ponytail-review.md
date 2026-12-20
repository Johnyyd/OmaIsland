---
name: ponytail-review
description: Review of uncommitted changes for OmaIsland
---
What this change does:
The uncommitted changes add multi-display screen selection support to OmaIsland, replacing the hard-coded primary-screen-only behavior with a configurable `screen` setting (`primary`, `focused`, or a specific monitor name). New files include ScreenModel.js (pure screen-picking logic) and updated Main.qml with a Displays settings menu, PiP screen clamping, and chip-based screen choice. Settings.js gains a `screenChoice()` helper. Tests cover the new ScreenModel.pick() function and Settings.screenChoice().

Load assumed: One person running the Omarchy shell plugin on a workstation with potentially multiple displays attached.

---

## Must fix:

1. **`ScreenModel.pick()` can return `null`** (ScreenModel.js:99) — When no screens match the choice and no primary screen exists, the function returns `null`. Main.qml now uses `screen: root.islandScreen` instead of the old `screen: root.primaryScreen`. If `islandScreen` is null, the pill/QML component may crash or fail to render, especially on unusual display configurations.

2. **`Settings.screenChoice()` accepts monitor names that could enable shell injection** (Settings.js:50-58, Main.qml:focusDisplay) — The function validates monitor names against `^[A-Za-z0-9_.:-]+$`, but the `focusDisplay()` function in Main.qml constructs a Hyprland dispatch command via string concatenation (`'hl.dsp.focus({ monitor = "' + n + '" })'). If a name somehow bypasses validation or the regex is insufficient, this could allow command injection into Hyprland.

3. **`Main.qml` sets `screen: root.islandScreen` without null guard** (Main.qml:6361) — The pill's `screen` property is now set to `root.islandScreen`, which is the result of `ScreenModel.pick()`. If `pick()` returns `null` (see finding #1), the QML component will either crash or display on no screen. The change from `root.primaryScreen` to `root.islandScreen` removes the implicit null-safety that the old code had.

## Should fix:

4. **`monitorCount` depends on `Hyprland.monitors.values` availability** (Main.qml:monitorRows) — The `monitorCount` property reads from `Hyprland.monitors.values` which may not be fully initialized at all times. If monitor data is unavailable, `monitorCount` could be 0 or undefined, causing the "Displays" section to incorrectly appear or disappear in the settings menu.

5. **`displaysNavIndex` can go out of bounds when monitors change** (Main.qml:onMonitorCountChanged) — The handler only resets navigation when `monitorCount` drops to ≤1, but doesn't clamp when going from 1→2+ monitors or when count decreases from N→M where N > M. If the index was 2 and monitors go from 3→2, `displaysNavIndex` would be out of bounds.

6. **`saveScreenChoice` mutates the `settings` object directly** (Main.qml:~6030-6042) — The function iterates `for (var k in settings)` and assigns `settings = entry`, then calls `shell.updateEntryInline()`. Direct mutation of the property var could cause reference instability if other code relies on the object reference being stable.

7. **`screenChoiceChips` skips monitors named "primary"/"focused"** (Main.qml:screenChoiceChips) — If a user has a monitor actually named "primary" or "focused", they cannot select it from the chips. The skipping is intentional to avoid keyword shadowing, but it means those users must type the name manually rather than use a chip.

8. **`onMonitorCountChanged` only handles N→1 monitor removal** (Main.qml:onMonitorCountChanged) — The handler checks `if (monitorCount > 1) return`, meaning it only acts when going from 2+→1 monitor. It doesn't address the reverse direction (1→2+), where `displaysNavIndex` stays at 0 (fine) but no explicit clamping or initialization occurs.

## Nice to have:

9. **Accessibility properties missing from Displays menu QML** (Main.qml:displays menu Column and chips) — The new Displays Column, chips, and monitor rows don't have `accessible` or `accessibleName` properties set, which may prevent screen readers from navigating the Displays settings properly.

10. **`screenChoice` function ordering in Settings.js** (Settings.js:50-58) — The function checks `!isRecord(value) || typeof value.screen !== "string"` and returns "primary". The order of checks could be reordered for minor readability improvement: check `typeof value !== "object"` first, then `!value`, then `typeof value.screen !== "string"`.

11. **`spriteFrameCount` already clamps correctly** (Settings.js:62-66, tests/settings.test.js:103-113) — The function at line 66 does `Math.max(1, Math.min(32, n))` which correctly returns 1 for n=0, matching the test at line 108 `assert.equal(Settings.spriteFrameCount({ spriteFrames: 0 }), 1)`. No fix needed, but worth noting the behavior is already correct.

---

**Verdict:** `fix 1 and 3 first` — The null-return from `ScreenModel.pick()` and the lack of null guard when setting `screen: root.islandScreen` in Main.qml are the highest-risk issues. Without a valid islandScreen, the pill cannot render, and the entire multi-display feature collapses. The shell-injection risk in `focusDisplay()` is also critical since it constructs shell commands from user-configurable values.

**Lean:** `-3 lines possible` by reordering the early-return checks in `Settings.screenChoice()` to reduce nesting depth, and by consolidating the `isRecord` check pattern that appears in both `Settings.js` and `ScreenModel.js` (though they serve slightly different purposes, the pattern is similar).

**Not checked:** Multi-display QML rendering with actual Hyprland monitors, IPC/mpv PiP integration, weather/Lyrics/clipboard/Tailscale/battery/notification integrations, full build/QML lint validation, and SystemModel/IslandMenus interactions.
