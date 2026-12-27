import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "BatteryModel.js" as BatteryModel
import "BluetoothModel.js" as BluetoothModel
import "NotificationModel.js" as NotificationModel
import "ClipboardModel.js" as ClipboardModel
import "LauncherModel.js" as LauncherModel
import "IslandMenus.js" as IslandMenus
import "NetworkModel.js" as NetworkModel
import "Lyrics.js" as Lyrics
import "Settings.js" as Settings
import "ScreenModel.js" as ScreenModel
import "SystemModel.js" as SystemModel
import "OverlayModel.js" as OverlayModel
import "/usr/share/omarchy/shell/plugins/menu/MenuModel.js" as OmarchyMenuModel

// OmaIsland: a Dynamic Island style pill. It idles as a clock, opens into
// now-playing, controls, system and lyrics cards, and takes over briefly for
// notifications, volume, brightness, workspaces, caps lock and power changes.
Item {
  id: root
  property var shell: null
  property var manifest: null
  property var settings: ({})

  readonly property string pluginId: manifest && manifest.id ? manifest.id : "io.github.tringuyen.island"
  readonly property var overlayConfig: OverlayModel.readConfig(settings)
  readonly property bool overlayEnabled: overlayConfig.enabled
  readonly property bool overlayAuto: overlayConfig.auto
  readonly property int overlayCount: overlaySliderDraft.count !== undefined
    ? Math.round(overlaySliderDraft.count) : overlayConfig.count
  readonly property real overlaySpeed: overlaySliderDraft.speed !== undefined
    ? overlaySliderDraft.speed : overlayConfig.speed
  readonly property int overlaySize: overlaySliderDraft.size !== undefined
    ? Math.round(overlaySliderDraft.size) : overlayConfig.size
  readonly property real overlayOpacity: Math.round((overlaySliderDraft.opacity !== undefined
    ? overlaySliderDraft.opacity : overlayConfig.opacity) * 100) / 100
  readonly property color overlayColor: OverlayModel.presets[
    overlayConfig.preset === "custom" ? "snow" : overlayConfig.preset
  ].color
  readonly property string overlayItemsKey: JSON.stringify(overlayConfig.items)
  readonly property var overlayPresetOptions: [
    { id: "snow", label: strings.t("overlay.presets.snow") },
    { id: "sakura", label: strings.t("overlay.presets.sakura") },
    { id: "halloween", label: strings.t("overlay.presets.halloween") },
    { id: "leaves", label: strings.t("overlay.presets.leaves") },
    { id: "hearts", label: strings.t("overlay.presets.hearts") },
    { id: "stars", label: strings.t("overlay.presets.stars") }
  ]
  readonly property string overlayPresetLabel: {
    if (overlayConfig.preset === "custom") return strings.t("overlay.custom")
    for (var i = 0; i < overlayPresetOptions.length; i++)
      if (overlayPresetOptions[i].id === overlayConfig.preset) return overlayPresetOptions[i].label
    return overlayConfig.preset
  }
  readonly property string overlaySummary: {
    if (!overlayEnabled) return strings.t("overlay.disabled")
    var summary = overlayPresetLabel
    if (overlayAuto) summary += " · " + strings.t("overlay.autoBadge")
    var shown = overlayConfig.items.length > 0 ? overlayCount : 0
    return summary + " · " + strings.tn("overlay.particleCount", shown).arg(shown)
  }
  property var overlaySliderDraft: ({})
  property bool overlayItemInputInvalid: false

  function saveOverlaySettings(changes) {
    var entry = Settings.merge(settings, changes)
    if (OverlayModel.readConfig(entry).preset === "custom")
      Object.assign(entry, OverlayModel.customSnapshot(entry))
    entry.id = pluginId
    if (Settings.equal(Settings.copy(settings), Settings.copy(entry))) return true
    if (!shell || typeof shell.updateEntryInline !== "function") {
      console.warn("OmaIsland: cannot save seasonal overlay settings")
      return false
    }
    var updated = shell.updateEntryInline(entry.id, entry)
    if (updated === false && !Settings.equal(Settings.copy(configEntry), Settings.copy(entry))) {
      console.warn("OmaIsland: shell rejected seasonal overlay settings")
      return false
    }
    settings = entry
    configEntry = entry
    savedSettings = Settings.copy(entry)
    saveSettingsCache()
    return true
  }
  function syncOverlaySeason() {
    if (!overlayAuto) return
    flushOverlaySliders()
    if (!overlayAuto) return
    var name = OverlayModel.presetForMonth(new Date().getMonth() + 1)
    var patch = OverlayModel.presetChanges(settings, name, true)
    if (settings.overlayAuto === true && settings.overlayPreset === name
        && JSON.stringify(settings.overlayItems) === JSON.stringify(patch.overlayItems)
        && Number(settings.overlayCount) === patch.overlayCount
        && Number(settings.overlaySpeed) === patch.overlaySpeed
        && Number(settings.overlaySize) === patch.overlaySize) return
    saveOverlaySettings(patch)
  }
  function setOverlayAuto(enabled) {
    flushOverlaySliders()
    if (!enabled) return saveOverlaySettings({ overlayAuto: false })
    var name = OverlayModel.presetForMonth(new Date().getMonth() + 1)
    var patch = OverlayModel.presetChanges(settings, name, true)
    return saveOverlaySettings(patch)
  }
  function selectOverlayPreset(name) {
    var presetName = String(name || "")
    if (!Object.prototype.hasOwnProperty.call(OverlayModel.presets, presetName)) return false
    flushOverlaySliders()
    var current = OverlayModel.readConfig(settings)
    // Clicking the already chosen preset must not wipe its tuned sliders;
    // Reset is the explicit way back to the defaults.
    if (!current.auto && current.preset === presetName) return true
    return saveOverlaySettings(OverlayModel.presetChanges(settings, presetName, false))
  }
  function selectOverlayCustom() {
    flushOverlaySliders()
    var current = OverlayModel.readConfig(settings)
    if (!current.auto && current.preset === "custom") return true
    return saveOverlaySettings(OverlayModel.customChanges(settings))
  }
  function resetOverlay() {
    overlaySliderSave.stop()
    overlaySliderDraft = ({})
    return saveOverlaySettings(OverlayModel.resetChanges())
  }
  function toggleSeasonalOverlay() {
    return saveOverlaySettings({ overlay: !overlayEnabled })
  }
  function resolveOverlaySource(item) {
    var path = String(item || "")
    if (path.indexOf("file://") === 0) return path
    if (path.indexOf("~/") === 0) path = homeDir + path.slice(1)
    return Qt.resolvedUrl(path).toString()
  }
  function overlaySourcePath(source) {
    var value = String(source || "")
    if (value.indexOf("file://") !== 0) return ""
    var path = value.slice(7)
    try { path = decodeURIComponent(path) } catch (e) {}
    return path
  }
  function saveOverlayItems(items) {
    flushOverlaySliders()
    if (!Array.isArray(items) || items.length > 12) return false
    var parsed = OverlayModel.parseItems(items)
    if (parsed.length !== items.length) return false
    return saveOverlaySettings({ overlayAuto: false, overlayPreset: "custom", overlayItems: parsed })
  }
  function commitOverlayItem(item) {
    var parsed = OverlayModel.parseItems([String(item || "")])
    if (parsed.length !== 1) {
      overlayItemInputInvalid = true
      console.warn("OmaIsland: seasonal overlay items must be up to 8 characters or a local image path up to 260 characters")
      return false
    }
    if (overlayConfig.items.length >= 12) {
      overlayItemInputInvalid = true
      console.warn("OmaIsland: seasonal overlay supports at most 12 items")
      return false
    }
    overlayItemInputInvalid = false
    var saved = saveOverlayItems(overlayConfig.items.concat(parsed))
    if (saved) {
      Qt.callLater(function() {
        if (!overlayItemsFlick) return
        overlayItemsFlick.contentX = Math.max(0,
          overlayItemsFlick.contentWidth - overlayItemsFlick.width)
      })
    }
    return saved
  }
  function addOverlayItem(value, fromInput) {
    var parsed = OverlayModel.parseItems([String(value || "")])
    if (parsed.length !== 1) {
      overlayItemInputInvalid = true
      console.warn("OmaIsland: seasonal overlay items must be up to 8 characters or a local image path up to 260 characters")
      return false
    }
    if (overlayConfig.items.length >= 12) {
      overlayItemInputInvalid = true
      console.warn("OmaIsland: seasonal overlay supports at most 12 items")
      return false
    }
    var item = parsed[0]
    if (OverlayModel.isImageItem(item)) {
      if (overlayItemCheck.running) return false
      var path = overlaySourcePath(resolveOverlaySource(item))
      if (path === "") {
        overlayItemInputInvalid = true
        console.warn("OmaIsland: seasonal overlay image path is not a local file: " + item)
        return false
      }
      overlayItemInputInvalid = false
      overlayItemCheck.pendingItem = item
      overlayItemCheck.pendingInput = fromInput === true ? overlayItemInput.text : ""
      overlayItemCheck.pendingFromInput = fromInput === true
      overlayItemCheck.command = ["test", "-f", path]
      overlayItemCheck.running = true
      return false
    }
    overlayItemInputInvalid = false
    return commitOverlayItem(item)
  }
  function pickOverlayImage() {
    if (!overlayFilePicker.running) overlayFilePicker.running = true
  }
  function removeOverlayItem(index) {
    if (index < 0 || index >= overlayConfig.items.length) return false
    var next = overlayConfig.items.slice()
    next.splice(index, 1)
    return saveOverlayItems(next)
  }
  function previewOverlaySetting(key, value) {
    var next = {}
    for (var k in overlaySliderDraft) next[k] = overlaySliderDraft[k]
    next[key] = Number(value)
    overlaySliderDraft = next
    overlaySliderSave.restart()
  }
  function flushOverlaySliders() {
    overlaySliderSave.stop()
    if (Object.keys(overlaySliderDraft).length > 0) commitOverlaySliders()
  }
  function commitOverlaySliders() {
    var changes = OverlayModel.sliderChanges(settings, overlaySliderDraft)
    overlaySliderDraft = ({})
    if (Object.keys(changes).length > 0) saveOverlaySettings(changes)
  }
  Timer {
    id: overlaySliderSave
    interval: 180
    repeat: false
    onTriggered: root.commitOverlaySliders()
  }
  Timer {
    interval: 3600000
    running: root.overlayAuto
    repeat: true
    triggeredOnStart: true
    onTriggered: root.syncOverlaySeason()
  }
  Process {
    id: overlayItemCheck
    property string pendingItem: ""
    property string pendingInput: ""
    property bool pendingFromInput: false
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) {
      var item = pendingItem
      var input = pendingInput
      var fromInput = pendingFromInput
      pendingItem = ""
      pendingInput = ""
      pendingFromInput = false
      if (code !== 0) {
        root.overlayItemInputInvalid = true
        console.warn("OmaIsland: seasonal overlay image does not exist: " + item)
        return
      }
      if (root.commitOverlayItem(item) && fromInput
          && overlayItemInput && overlayItemInput.text === input)
        overlayItemInput.text = ""
    }
  }
  Process {
    id: overlayFilePicker
    property string pickedPath: ""
    command: ["omarchy-file-select", "--title", strings.t("overlay.pickFileTitle"),
      "--extensions", "png gif webp svg jpg jpeg"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: overlayFilePicker.pickedPath = text.trim()
    }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) {
      var path = pickedPath
      pickedPath = ""
      if (code !== 0 || path === "") return
      root.addOverlayItem(path, false)
    }
  }

  // The pill lives on one screen. `screen` in the plugin settings picks it:
  // "primary" (the monitor at the layout origin) by default, "focused" to
  // follow the monitor with focus, or a monitor name to pin it. Hyprland
  // has no explicit primary flag, so ScreenModel takes the active monitor
  // at (0,0) as primary; a choice that matches nothing falls back to it,
  // and with a single display every choice is that display.
  readonly property string screenChoice: Settings.screenChoice(settings)
  readonly property var islandScreen: {
    // Reading focusedMonitor first makes the binding re-run when focus
    // moves, which is what "focused" has to follow.
    var focused = Hyprland.focusedMonitor
    var monitors = Hyprland.monitors ? Hyprland.monitors.values : []
    return ScreenModel.pick(Quickshell.screens, monitors, root.screenChoice)
  }

  // ---- Displays: one row per attached monitor for the Displays menu, plus
  //      the monitor with focus and the screen the pill is actually on. The
  //      rows read only stable fields (name, geometry), so a focus change
  //      rewrites the focus labels alone instead of the model and every
  //      delegate in it.
  readonly property var monitorRows: {
    var mons = Hyprland.monitors && Hyprland.monitors.values ? Hyprland.monitors.values : []
    var out = []
    for (var i = 0; i < mons.length; i++) {
      var m = mons[i]
      if (!m || !m.name || Number(m.width) <= 0 || Number(m.height) <= 0) continue
      out.push({
        name: String(m.name), x: Number(m.x), y: Number(m.y),
        w: Number(m.width), h: Number(m.height),
        scale: Number(m.scale) || 1, desc: String(m.description || "")
      })
    }
    return out
  }
  readonly property int monitorCount: monitorRows.length
  readonly property string focusedMonitorName: {
    var m = Hyprland.focusedMonitor
    return m && m.name ? String(m.name) : ""
  }
  readonly property string islandScreenName:
    islandScreen && islandScreen.name ? String(islandScreen.name) : ""

  // The pill-screen chips: the two behaviours first, then every attached
  // connector pinned by name. A connector that happens to be called
  // "primary" or "focused" is skipped so it cannot shadow the keyword.
  readonly property var screenChoiceChips: {
    var chips = [
      { value: "primary", label: strings.t("displays.primary") },
      { value: "focused", label: strings.t("displays.focused") }
    ]
    for (var i = 0; i < monitorRows.length; i++) {
      var n = monitorRows[i].name
      if (n === "primary" || n === "focused") continue
      chips.push({ value: n, label: n })
    }
    return chips
  }

  // Persist `screen` the way opacity is saved: the entry keeps every other
  // setting and the shell writes shell.json for us. The value goes through
  // Settings.screenChoice, so an unusable choice lands on "primary" rather
  // than in the file.
  function saveScreenChoice(choice) {
    var v = Settings.screenChoice({ screen: String(choice) })
    var entry = { id: pluginId }
    for (var k in settings) if (k !== "id") entry[k] = settings[k]
    entry.screen = v
    settings = entry
    if (shell && typeof shell.updateEntryInline === "function") shell.updateEntryInline(entry.id, entry)
    return v
  }
  // Toggle the album-art backdrop the same way, so `artbg` over IPC flips
  // the setting in shell.json instead of leaving it to be edited by hand.
  function toggleArtBackground() {
    var entry = { id: pluginId }
    for (var k in settings) if (k !== "id") entry[k] = settings[k]
    entry.artBackground = !Settings.artBackgroundEnabled(settings)
    settings = entry
    if (shell && typeof shell.updateEntryInline === "function") shell.updateEntryInline(entry.id, entry)
    return entry.artBackground
  }
  // Focus a display through the same dispatcher the workspaces widget uses
  // to jump to a monitor. The name comes from Hyprland, but it is still
  // matched against the connector grammar before it reaches the expression.
  function focusDisplay(name) {
    var n = String(name || "")
    if (!/^[A-Za-z0-9_.:-]+$/.test(n)) return false
    Hyprland.dispatch('hl.dsp.focus({ monitor = "' + n + '" })')
    return true
  }
  property int displaysNavIndex: 0
  function displaysNavMove(delta) {
    var count = monitorRows.length
    if (count === 0) { displaysNavIndex = 0; return }
    var pos = displaysNavIndex
    if (pos < 0 || pos >= count) pos = delta > 0 ? -1 : 0
    displaysNavIndex = ((pos + delta) % count + count) % count
  }
  function focusDisplayAt(index) {
    var row = monitorRows[index]
    if (row) focusDisplay(row.name)
  }
  // The section only exists with several displays attached, so a second
  // monitor unplugged while it is open must not leave the menu pointing at
  // a section that is no longer in menuSections.
  onMonitorCountChanged: {
    if (monitorCount > 1) return
    if (settingsFocus === "displays") settingsFocus = "wifi"
    if (pendingSettingsFocus === "displays") pendingSettingsFocus = "wifi"
    if (displaysNavIndex >= monitorCount) displaysNavIndex = 0
  }

  // Remote lookups run through fetch.sh, which stops curl at the byte budget
  // and prints nothing for oversized responses, so the shell never buffers an
  // unbounded response; each caller chooses when it runs.
  readonly property string fetchScript: Qt.resolvedUrl("fetch.sh").toString().replace("file://", "")
  readonly property string searchScript: Qt.resolvedUrl("search.sh").toString().replace("file://", "")
  readonly property string barWidgetScript: Qt.resolvedUrl("bar-widgets.sh").toString().replace("file://", "")
  readonly property string networkInfoScript: Qt.resolvedUrl("network-info.sh").toString().replace("file://", "")
  readonly property string networkPreferScript: Qt.resolvedUrl("network-prefer.sh").toString().replace("file://", "")
  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property int lyricsMaxBytes: 524288
  // wttr's j1 report carries current conditions and the next days in one
  // bounded response (usually well under 64 KiB).
  readonly property int weatherMaxBytes: 65536

  // Disabling a plugin makes the shell drop its shell.json entry, so it comes
  // back on re-enable with only an id: lyrics, weather, clocks and opacity are
  // all gone. Cache the last values seen and put them back when they return.
  readonly property string stateDir: {
    var home = Quickshell.env("XDG_STATE_HOME")
    if (!home) home = Quickshell.env("HOME") + "/.local/state"
    return home
  }
  readonly property string settingsCachePath: stateDir + "/omarchy/oma-island-settings.json"
  property var savedSettings: ({})
  property bool savedSettingsReady: false
  property var configEntry: null
  property bool configReady: false
  property int restoreAttempts: 0
  onShellChanged: if (shell) root.reconcileSettings()

  // Service plugins are handed no settings, so read this plugin's entry (and
  // the bar layout) from shell.json and follow edits to it.
  FileView {
    id: configFile
    path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/shell.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try {
        var cfg = JSON.parse(text())
        var list = cfg && Array.isArray(cfg.plugins) ? cfg.plugins : []
        var entry = null
        for (var i = 0; i < list.length; i++)
          if (list[i] && list[i].id === root.pluginId) { entry = list[i]; break }
        root.configEntry = entry
        root.configReady = true
        root.reconcileSettings()
        var ids = ({})
        var zones = []
        root.weatherUnit = ""
        var layout = cfg && cfg.bar && cfg.bar.layout ? cfg.bar.layout : null
        if (layout) for (var section in layout) {
          var entries = layout[section]
          if (!Array.isArray(entries)) continue
          for (var j = 0; j < entries.length; j++) {
            var barEntry = entries[j]
            var eid = barEntry && typeof barEntry === "object" ? barEntry.id : barEntry
            if (typeof eid === "string" && eid !== "") ids[eid] = true
            if (eid === "omarchy.weather" && barEntry && typeof barEntry === "object")
              root.weatherUnit = String(barEntry.unit || "")
            // Elsewhen is the bar's world clock. When the island has no clocks
            // of its own, its menu shows the cities already on the bar.
            if (eid === "omarchy.elsewhen" && barEntry && Array.isArray(barEntry.cities))
              for (var k = 0; k < barEntry.cities.length && zones.length < 6; k++) {
                var city = barEntry.cities[k]
                if (!city || typeof city.zone !== "string" || city.zone === "") continue
                if (!/^[A-Za-z0-9_+\-\/]+$/.test(city.zone)) continue
                zones.push({ label: String(city.name || city.zone.split("/").pop()), tz: city.zone })
              }
          }
        }
        root.barWidgetIds = ids
        root.barClockZones = zones
        root.refreshBarWidgets()
      } catch (e) { /* keep the last good settings while the file is mid-write */ }
    }
  }
  FileView {
    id: settingsCache
    path: root.settingsCachePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      if (text().trim()) {
        try { parsed = JSON.parse(text()) } catch (e) { parsed = null }
      }
      root.savedSettings = Settings.isRecord(parsed) ? parsed : ({})
      root.savedSettingsReady = true
      root.reconcileSettings()
    }
    onLoadFailed: function(error) {
      root.savedSettings = ({})
      root.savedSettingsReady = true
      root.reconcileSettings()
    }
    onSaveFailed: function(error) {
      console.warn("OmaIsland: cannot save its settings cache:", FileViewError.toString(error))
    }
  }
  // Merge the cache with shell.json, then write back whatever the entry lost.
  // Waits for both files so the first read of either cannot look like a reset.
  function reconcileSettings() {
    if (!root.configReady || !root.savedSettingsReady) return
    var result = Settings.fill(root.configEntry, root.savedSettings)
    if (!Settings.equal(result.cache, root.savedSettings)) {
      root.savedSettings = result.cache
      root.saveSettingsCache()
    }
    root.settings = result.settings
    if (!result.missing) return
    root.restoreSettings(result.settings)
  }
  function saveSettingsCache() {
    var next = JSON.stringify(root.savedSettings)
    if (next === settingsCache.text()) return
    settingsCache.setText(next)
  }
  function restoreSettings(effective) {
    if (!root.shell || typeof root.shell.updateEntryInline !== "function") return
    var entry = { id: root.pluginId }
    for (var key in effective) entry[key] = effective[key]
    var restored = false
    try { restored = root.shell.updateEntryInline(root.pluginId, entry) === true }
    catch (e) { restored = false }
    // The enable write may still be in flight while the plugin loads; retry
    // briefly rather than leaving shell.json with a bare id entry.
    if (!restored && root.restoreAttempts < 4) {
      root.restoreAttempts++
      restoreRetry.restart()
    } else {
      root.restoreAttempts = 0
    }
  }
  Timer {
    id: restoreRetry
    interval: 500
    repeat: false
    onTriggered: root.reconcileSettings()
  }
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ---- Theme. The pill stays black, so theme text colours are lifted to a
  // minimum lightness to stay readable on it.
  function lift(c, minL) { return Qt.hsla(c.hslHue, c.hslSaturation, Math.max(c.hslLightness, minL), 1) }
  readonly property color fg: lift(Commons.Color.foreground, 0.88)
  readonly property color dim: lift(Commons.Color.muted, 0.7)
  readonly property color accent: lift(Commons.Color.accent, 0.62)
  readonly property color urgent: Commons.Color.urgent
  readonly property color orange: "#ff9f0a"
  readonly property color green: "#30d158"
  property real dragOpacity: -1
  readonly property real bodyOpacity: dragOpacity >= 0 ? dragOpacity
    : (settings && settings.opacity !== undefined ? Math.max(0.3, Math.min(1, Number(settings.opacity))) : 0.7)
  // Opacity updates apply live through dragOpacity; the shell.json write and
  // settings merge are deferred until the slider or wheel settles.
  function saveOpacity(v) {
    opacitySave.stop()
    var entry = { id: pluginId }
    for (var k in settings) if (k !== "id") entry[k] = settings[k]
    entry.opacity = Math.round(v * 100) / 100
    settings = entry
    dragOpacity = -1
    if (shell && typeof shell.updateEntryInline === "function") shell.updateEntryInline(entry.id, entry)
  }
  function nudgeOpacity(dir) {
    var v = Math.max(0.3, Math.min(1, root.bodyOpacity + dir * 0.05))
    v = Math.round(v * 100) / 100
    if (v === root.bodyOpacity) return
    root.dragOpacity = v
    opacitySave.restart()
  }
  Timer {
    id: opacitySave
    interval: 180
    repeat: false
    onTriggered: if (root.dragOpacity >= 0) root.saveOpacity(root.dragOpacity)
  }
  readonly property color bodyColor: Qt.rgba(0, 0, 0, bodyOpacity)
  // The launcher is a working surface, so it keeps a readable backdrop even
  // when the pill itself is set fairly transparent.
  readonly property real surfaceOpacity: launcherOpen ? Math.max(0.93, bodyOpacity) : bodyOpacity
  readonly property color chip: Qt.rgba(fg.r, fg.g, fg.b, 0.12)

  // ---- Media
  readonly property var mpvWindow: findMpvWindow()
  readonly property var player: pickPlayer()
  readonly property bool hasMedia: player !== null && (!!player.trackTitle || !!player.trackArtist)
  readonly property bool playing: player !== null && player.isPlaying
  readonly property string mediaPlayerName: player
    ? String(player.identity || player.desktopEntry || "").trim() : ""

  // ---- Album-art backdrop: the playing record's artwork, blurred and
  //      dimmed, fills the capsule behind the cards. It only shows on the
  //      media surfaces — the compact pill, the now-playing card and the
  //      lyrics card — while the dense controls and system pages, the
  //      launcher and the service menus keep the flat surface so their
  //      rows stay readable. "artBackground": false in the settings turns
  //      it off; the two values below are paint, tuned by hand.
  readonly property string artBackdropSource: (Settings.artBackgroundEnabled(settings)
    && root.hasMedia && root.player && root.player.trackArtUrl)
    ? String(root.player.trackArtUrl) : ""
  readonly property bool artBackdropOn: root.artBackdropSource !== "" && root.hasMedia
    && !root.tucked && !root.launcherOpen && !root.settingsMenuOpen && !root.trayMenuOpen
    && (!root.expanded || root.page === 0 || root.page === 3)
  // How much of the artwork shows through, and how hard it is dimmed under
  // the cards. The dim keeps the lifted, near-white text readable
  // over a pale cover: fg is forced to a lightness of at least 0.88, so the
  // backdrop has to stay well under that.
  readonly property real artBackdropStrength: 0.85
  readonly property color artBackdropDim: Qt.rgba(0, 0, 0, 0.55)
  property bool mpvPlaying: true
  property string mpvTitle: ""
  property real mpvPosition: 0
  property real mpvDuration: 0
  property bool mpvIpcAvailable: false
  property bool mpvLoopEnabled: false
  property string mpvThumbnailUrl: ""
  readonly property string mpvSocketPath:
    (Quickshell.env("XDG_CONFIG_HOME") || (root.homeDir + "/.config")) + "/mpv/oma-island.sock"
  readonly property string mpvIpcScript:
    Qt.resolvedUrl("mpv-ipc.py").toString().replace("file://", "")
  function findMpvWindow() {
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    var best = null
    var bestFocus = Infinity
    for (var i = 0; i < values.length; i++) {
      var t = values[i]
      if (!t) continue
      var ipc = t.lastIpcObject || {}
      var wayland = t.wayland || null
      var appId = String((wayland && wayland.appId) || ipc["class"] || "")
      if (!IslandMenus.isMpvAppId(appId)) continue
      var focus = Number(ipc.focusHistoryID)
      if (isNaN(focus)) focus = Infinity
      if (best === null || focus < bestFocus) {
        best = t
        bestFocus = focus
      }
    }
    return best
  }
  function pickPlayer() {
    var list = Mpris.players ? Mpris.players.values : []
    var playingMeta = null
    var playingAny = null
    var pausedMeta = null
    var pausedAny = null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      var hasMeta = !!(p.trackTitle || p.trackArtist)
      if (p.isPlaying) {
        if (hasMeta) {
          if (!playingMeta) playingMeta = p
        } else if (!playingAny) {
          playingAny = p
        }
      } else if (hasMeta) {
        if (!pausedMeta) pausedMeta = p
      } else if (!pausedAny) {
        pausedAny = p
      }
    }
    // A paused browser keeps its paused player's metadata but also leaves a
    // stopped, metadata-less player registered; picking the first inactive
    // player blindly made hasMedia false and hid an open PiP while paused.
    return playingMeta || (mpvWindow ? mpvPlayer : null) || playingAny || pausedMeta || pausedAny
  }
  function queryMpvStatus() {
    if (!mpvWindow || mpvStatusProc.running) return
    mpvStatusProc.command = ["python3", mpvIpcScript, mpvSocketPath, "status"]
    mpvStatusProc.running = true
  }
  function sendMpvCommand(action, value) {
    if (!mpvIpcAvailable || mpvActionProc.running) return
    var command = ["python3", mpvIpcScript, mpvSocketPath, action]
    if (value !== undefined) command.push(String(value))
    mpvActionProc.command = command
    mpvActionProc.running = true
  }
  function requestMpvThumbnail() {
    if (!mpvIpcAvailable || mpvThumbnailProc.running) return
    mpvThumbnailProc.command = ["python3", mpvIpcScript, mpvSocketPath, "thumbnail"]
    mpvThumbnailProc.running = true
  }
  QtObject {
    id: mpvPlayer
    readonly property string trackTitle: {
      if (!root.mpvWindow) return ""
      var wayland = root.mpvWindow.wayland || null
      var ipc = root.mpvWindow.lastIpcObject || {}
      var title = String((wayland && wayland.title) || ipc.title || "")
      return String(root.mpvTitle || title.replace(/\s+[-—]\s+mpv$/i, "")).trim()
    }
    readonly property string trackArtist: ""
    readonly property string identity: "mpv Media Player"
    readonly property string desktopEntry: "mpv"
    readonly property string trackArtUrl: root.mpvThumbnailUrl
    readonly property bool isPlaying: root.mpvPlaying
    readonly property bool canControl: root.mpvIpcAvailable
    readonly property bool canPlay: root.mpvIpcAvailable
    readonly property bool loopSupported: true
    readonly property int loopState: root.mpvLoopEnabled ? MprisLoopState.Track : MprisLoopState.None
    readonly property bool positionSupported: root.mpvIpcAvailable
    readonly property bool lengthSupported: root.mpvIpcAvailable && root.mpvDuration > 0
    readonly property bool canSeek: root.mpvIpcAvailable && root.mpvDuration > 0
    readonly property real position: root.mpvPosition
    readonly property real length: root.mpvDuration
    readonly property string dbusName: "mpv-window"
    function previous() { root.sendMpvCommand("previous") }
    function next() { root.sendMpvCommand("next") }
    function togglePlaying() { root.sendMpvCommand("toggle") }
    function play() { root.sendMpvCommand("play") }
    function toggleRepeat() { root.sendMpvCommand("repeat", root.mpvLoopEnabled ? "no" : "inf") }
  }
  onMpvWindowChanged: {
    mpvIpcAvailable = false
    mpvTitle = ""
    mpvPosition = 0
    mpvDuration = 0
    mpvLoopEnabled = false
    mpvThumbnailUrl = ""
    if (mpvWindow) queryMpvStatus()
  }
  onMpvIpcAvailableChanged: if (mpvIpcAvailable) requestMpvThumbnail()
  onMpvTitleChanged: if (mpvIpcAvailable) requestMpvThumbnail()
  Process {
    id: mpvStatusProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var fallbackTitle = root.mpvWindow && root.mpvWindow.wayland
          ? root.mpvWindow.wayland.title : ""
        var status = IslandMenus.parseMpvStatus(text, fallbackTitle)
        if (!status) return
        root.mpvTitle = status.title
        root.mpvPosition = status.position
        root.mpvDuration = status.duration
        root.mpvPlaying = status.isPlaying
        root.mpvLoopEnabled = status.loopEnabled
        root.mpvIpcAvailable = true
        root.syncPosition()
      }
    }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(code) { if (code !== 0) root.mpvIpcAvailable = false }
  }
  Process { id: mpvActionProc }
  Process {
    id: mpvThumbnailProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (text.trim() === "") return
        var result = null
        try { result = JSON.parse(text) } catch (e) {
          console.warn("mpv thumbnail helper returned invalid JSON")
          return
        }
        if (!result || typeof result.url !== "string" || !result.url.startsWith("file://")) {
          console.warn("mpv thumbnail helper returned no local image")
          return
        }
        root.mpvThumbnailUrl = result.url + "?v=" + Date.now()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() !== "") console.warn("mpv thumbnail: " + text.trim())
    }
  }
  Timer {
    id: mpvStatusTimer
    interval: root.mpvIpcAvailable ? 500 : 2000
    repeat: true
    triggeredOnStart: true
    running: !!root.mpvWindow && (!root.mpvIpcAvailable || root.player === mpvPlayer)
    onTriggered: root.queryMpvStatus()
  }

  // Repeat current track. Players exposing MPRIS LoopStatus get Track directly;
  // browsers and players that ignore it are restarted when they reach the end.
  property bool repeatOn: false
  readonly property bool nativeRepeat: player !== null && player.loopSupported
    && player.loopState !== MprisLoopState.None
  readonly property bool repeatActive: repeatOn || nativeRepeat
  property string repeatWatchKey: ""
  property real repeatLastPos: -1
  property real repeatLastLen: 0
  property bool repeatWasPlaying: false
  function resetRepeatWatch() {
    repeatWatchKey = ""
    repeatLastPos = -1
    repeatLastLen = 0
    repeatWasPlaying = false
  }
  function applyRepeat() {
    var p = root.player
    if (!p || p === mpvPlayer || !p.canControl || !p.loopSupported) return
    var want = root.repeatOn ? MprisLoopState.Track : MprisLoopState.None
    if (p.loopState === want) return
    try { p.loopState = want } catch (e) {}
  }
  function toggleRepeat() {
    if (root.player === mpvPlayer) {
      mpvPlayer.toggleRepeat()
      return
    }
    root.repeatOn = !root.repeatActive
    root.applyRepeat()
    root.resetRepeatWatch()
  }
  function watchRepeat() {
    var p = root.player
    if (!p || !root.repeatOn || root.nativeRepeat || !root.hasMedia
        || p === mpvPlayer || !p.positionSupported || !p.canSeek) {
      root.resetRepeatWatch()
      return
    }
    var key = (p.dbusName || "") + "|" + (p.trackTitle || "") + "|" + (p.trackArtist || "")
    if (key !== repeatWatchKey) {
      repeatWatchKey = key
      repeatLastPos = -1
      repeatLastLen = 0
      repeatWasPlaying = false
    }
    var len = p.lengthSupported ? (p.length || 0) : 0
    if (len <= 0) {
      repeatLastPos = -1
      repeatLastLen = 0
      repeatWasPlaying = false
      return
    }
    if (p.positionSupported) p.positionChanged()
    var pos = p.position || 0
    if (p.isPlaying) {
      // The window is deliberately wide: a 100ms poll can land past a
      // narrow threshold, and once the player advances to the next track
      // the moment to restart this one is gone. Skipping the final
      // fraction of a second is the price of a reliable loop.
      if (pos >= len - 0.6) {
        p.position = 0
        repeatLastPos = 0
        repeatLastLen = len
        repeatWasPlaying = true
        return
      }
      repeatLastPos = pos
      repeatLastLen = len
      repeatWasPlaying = true
      return
    }
    // Stopped or ended. Restart only when the last observed position was at
    // the end, so pausing mid-track does not jump back to the start.
    if (repeatWasPlaying && repeatLastLen > 0 && repeatLastPos >= repeatLastLen - 0.6) {
      p.position = 0
      if (p.canPlay) p.play()
      repeatLastPos = 0
      repeatLastLen = len
      repeatWasPlaying = false
      return
    }
    repeatWasPlaying = false
    repeatLastPos = pos
  }
  onPlayerChanged: {
    resolvePipToplevel()
    if (!player) {
      repeatOn = false
      resetRepeatWatch()
      return
    }
    applyRepeat()
    resetRepeatWatch()
  }
  Timer {
    id: repeatWatch
    interval: 100
    repeat: true
    triggeredOnStart: true
    running: root.repeatOn && root.hasMedia && !root.nativeRepeat
    onTriggered: root.watchRepeat()
  }

  // Picture-in-picture: a live miniature of the player's window in the
  // corner (see pipWin below), plus independent PiP windows for chosen apps.
  property bool pipOn: false
  property var appPipAddresses: []
  function normalizeWindowAddress(address) {
    return String(address || "").trim().replace(/^0x/i, "").toLowerCase()
  }
  function findPipToplevelByAddress(address) {
    var bare = normalizeWindowAddress(address)
    if (bare === "") return null
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    for (var i = 0; i < values.length; i++) {
      var t = values[i]
      if (!t) continue
      var addr = normalizeWindowAddress(t.address || (t.lastIpcObject && t.lastIpcObject.address) || "")
      if (addr === bare) return t.wayland || null
    }
    return null
  }
  function hasAppPip(address) {
    var bare = normalizeWindowAddress(address)
    return bare !== "" && appPipAddresses.indexOf(bare) >= 0
  }
  function toggleAppPip(address) {
    var bare = normalizeWindowAddress(address)
    if (bare === "") return
    if (appPipAddresses.indexOf(bare) >= 0) {
      appPipAddresses = appPipAddresses.filter(function(a) { return a !== bare })
    } else if (findPipToplevelByAddress(bare) !== null) {
      appPipAddresses = appPipAddresses.concat([bare])
    }
  }
  function closeAppPip(address) {
    var bare = normalizeWindowAddress(address)
    if (bare === "") return
    appPipAddresses = appPipAddresses.filter(function(a) { return a !== bare })
  }
  // The chosen window is sticky. Switching tracks or videos makes the
  // MPRIS title and the window title disagree for a moment, and a browser
  // with several windows then matches no title at all — a strict re-pick
  // dropped the box exactly when the user changed songs. The last matched
  // window is therefore held while media is still present in the same app,
  // and released only when its window closes, PiP is switched off, or
  // metadata stays gone past a short grace period.
  readonly property var pipCandidate: root.pipOn ? root.pickPipToplevel() : null
  property var pipToplevel: null
  readonly property bool pipWindowOn: root.pipOn && root.pipToplevel !== null
  function pipToplevelAlive(t) {
    if (!t) return false
    var list = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []
    for (var i = 0; i < list.length; i++)
      if (list[i] === t) return true
    return false
  }
  function pipHeldSourceMatchesPlayer() {
    var kept = pipToplevel
    if (!kept || !player) return false
    return IslandMenus.mediaAppMatches(String(kept.appId || ""),
      String(player.desktopEntry || ""), String(player.identity || ""))
  }
  function resolvePipToplevel() {
    var fresh = pipCandidate
    if (fresh) {
      pipReleaseTimer.stop()
      pipToplevel = fresh
      return
    }
    var kept = pipToplevel
    if (!kept || !pipOn || !pipToplevelAlive(kept)) {
      pipReleaseTimer.stop()
      pipToplevel = null
      return
    }
    if (hasMedia && pipHeldSourceMatchesPlayer()) {
      pipReleaseTimer.stop() // hold again: cancel a grace started earlier
      return                   // titles are mid-transition
    }
    // Media vanished or the player changed apps without a match: hold the
    // last source briefly so a momentary MPRIS gap during a track change
    // does not blink the box away, then let it go.
    if (!pipReleaseTimer.running) pipReleaseTimer.start()
  }
  Timer {
    id: pipReleaseTimer
    interval: 3000
    onTriggered: {
      // Re-check before letting go: metadata may have come back while the
      // grace was running, in which case the source is held after all.
      if (root.pipOn && root.hasMedia && root.pipToplevel
          && root.pipToplevelAlive(root.pipToplevel)
          && root.pipHeldSourceMatchesPlayer()) return
      root.pipToplevel = null
    }
  }
  onPipCandidateChanged: resolvePipToplevel()
  onPipOnChanged: resolvePipToplevel()
  onHasMediaChanged: resolvePipToplevel()
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() { root.resolvePipToplevel() }
  }
  // The browser decorates its window title with the tab count and
  // " - YouTube - Chromium", and it can wrap @mentions in invisible BiDi
  // marks (U+202A–U+202E) that the MPRIS title does not carry, so a plain
  // substring compare fails for whole songs. Matching runs on a normalized
  // form instead: invisible characters dropped, whitespace collapsed.
  function normalizeMediaTitle(s) {
    return String(s || "")
      .replace(/[\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]/g, "")
      .replace(/\s+/g, " ")
      .trim()
      .toLowerCase()
  }
  function pickPipToplevel() {
    if (!hasMedia || !player) return null
    if (player === mpvPlayer && mpvWindow) {
      var mpvIpc = mpvWindow.lastIpcObject || {}
      var mpvAddress = mpvWindow.address || mpvIpc.address || ""
      var mpvSource = findPipToplevelByAddress(mpvAddress)
      if (mpvSource) return mpvSource
    }
    var list = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []
    var title = normalizeMediaTitle(player.trackTitle)
    var entry = String(player.desktopEntry || "").toLowerCase()
    var ident = String(player.identity || "").toLowerCase()
    var best = null
    var bestScore = 0
    var appHit = null
    var appCount = 0
    for (var i = 0; i < list.length; i++) {
      var t = list[i]
      if (!t) continue
      var tt = normalizeMediaTitle(t.title)
      var app = String(t.appId || "").toLowerCase()
      var appMatch = IslandMenus.mediaAppMatches(app, entry, ident)
      var score = 0
      if (title && tt && (tt.indexOf(title) >= 0 || title.indexOf(tt) >= 0)) score += 3
      if (appMatch) { score += 1; appCount += 1; appHit = t }
      if (score > bestScore) { bestScore = score; best = t }
    }
    // With no track title only a single window of the player's app may be
    // taken, so a browser's other windows are never mirrored by accident.
    if (bestScore >= (title ? 3 : 1) && (title || appCount === 1)) return best
    // No title match: fall back to the app only when a single window
    // belongs to it, so a browser's other windows are never mirrored.
    return appCount === 1 ? appHit : null
  }

  // MPRIS reports position on demand; mpv IPC supplies the current values.
  property real pos: 0
  property real len: 0
  function fmt(sec) {
    sec = Math.max(0, Math.floor(sec))
    var m = Math.floor(sec / 60), s = sec % 60
    return m + ":" + (s < 10 ? "0" : "") + s
  }
  function syncPosition() {
    if (!player) { pos = 0; len = 0; return }
    if (player !== mpvPlayer && player.positionSupported) player.positionChanged()
    pos = player.position || 0
    len = player.lengthSupported ? (player.length || 0) : 0
  }
  function seekPlayer(p, position) {
    if (!p || !p.canSeek || !p.positionSupported) return
    var target = Math.max(0, Number(position) || 0)
    if (p === mpvPlayer) root.sendMpvCommand("seek", target)
    else p.position = target
  }
  Timer {
    // The lyrics overlay needs a live position even while the pill is idle,
    // so the poll follows the overlay (as soon as the track has synced
    // lines) rather than the takeover — which itself needs a lyric index to
    // start, so keying the poll off it would deadlock.
    interval: (root.lyricsOverlayOn && root.hasSyncedLines) ? 500 : 1000
    repeat: true
    running: root.hasMedia && ((root.lyricsOverlayOn && root.hasSyncedLines && root.playing)
      || (root.expanded && (root.page === 0 || root.page === root.lyricsPage)))
    triggeredOnStart: true
    onTriggered: root.syncPosition()
  }

  // ---- Lyrics: on unless "lyrics": false. Each track is looked up once.
  readonly property bool lyricsEnabled: Settings.lyricsEnabled(settings)
  property bool lyricsOverlayOn: false
  // Per-track sync offsets (trackKey -> seconds), persisted in Island's
  // state file. Added to the position before the line lookup, so a
  // positive offset shows each line earlier.
  property var lyricsOffsets: ({})
  readonly property real lyricsOffset: {
    var v = trackKey !== "" && lyricsOffsets ? Number(lyricsOffsets[trackKey]) : 0
    return Lyrics.clampOffset(v)
  }
  readonly property string lyricsUA: "OmaIsland/1.0.0 (+https://github.com/Johnyyd/OmaIsland)"
  property var lyrics: null
  property int lyricsSerial: 0
  readonly property int lyricsPage: 3
  readonly property int pageCount: lyricsEnabled ? 4 : 3
  readonly property bool hasSyncedLines: !!lyrics && lyrics.lines.length > 0
  readonly property bool hasPlainLines: !!lyrics && lyrics.plain !== ""
  readonly property int lyricIndex: hasSyncedLines ? Lyrics.activeLine(lyrics.lines, pos + 0.25 + lyricsOffset) : -1
  readonly property bool lyricsOverlayWaiting: lyricsOverlayOn && hasMedia
    && (!hasSyncedLines || lyricIndex < 0)
  function lyricsOffsetLabel() { return Lyrics.formatOffset(lyricsOffset) }
  function adjustLyricsOffset(delta) {
    if (trackKey === "") return
    var next = Lyrics.clampOffset(lyricsOffset + (Number(delta) || 0))
    var copy = {}
    for (var k in lyricsOffsets) copy[k] = lyricsOffsets[k]
    if (next === 0) {
      delete copy[trackKey]
    } else {
      if (copy[trackKey] === undefined && Object.keys(copy).length >= 200)
        delete copy[Object.keys(copy)[0]]
      copy[trackKey] = next
    }
    lyricsOffsets = copy
    saveIslandState()
  }
  function clearLyricsOffset() {
    if (trackKey === "" || lyricsOffset === 0) return
    adjustLyricsOffset(-lyricsOffset)
  }
  // The two-line lyrics overlay, inside the pill itself. It behaves like
  // any transient takeover (volume or a notification can interrupt it and
  // it comes back afterwards) except it stays until toggled off.
  function lyricsOverlayShouldShow() {
    // Explicit surfaces win: while the launcher or a menu is open the
    // overlay pauses instead of rendering behind their content, and
    // resumes when they close (see the change handlers below).
    return lyricsOverlayOn && hasSyncedLines && lyricIndex >= 0
      && (!(fullscreenActive && fullscreenTuck) || hovered)
      && !launcherOpen && !settingsMenuOpen && !trayMenuOpen && !menuSwitching
  }
  function applyLyricsTakeover() {
    if (lyricsOverlayWaiting) {
      peek = false
      peekTimer.stop()
    }
    if (takeover === "lyrics" && !lyricsOverlayShouldShow()) takeover = ""
    else if (takeover === "" && lyricsOverlayShouldShow()) takeover = "lyrics"
  }
  function setLyricsOverlay(on) {
    lyricsOverlayOn = on
    saveIslandState()
    // Catch the position up now, so enabling the overlay mid-track can put
    // the current line up immediately instead of waiting for the next poll.
    syncPosition()
    applyLyricsTakeover()
  }
  onLyricsOverlayOnChanged: applyLyricsTakeover()
  onLauncherOpenChanged: applyLyricsTakeover()
  onMenuSwitchingChanged: applyLyricsTakeover()
  onHasSyncedLinesChanged: applyLyricsTakeover()
  onLyricIndexChanged: {
    applyLyricsTakeover()
    if (takeover === "lyrics") lyricOverlayFade.restart()
  }
  onLyricsEnabledChanged: {
    if (page > pageCount - 1) page = 0
    if (lyricsEnabled) lyricsDebounce.restart()
    applyLyricsTakeover()
  }
  function fetchLyrics() {
    if (!lyricsEnabled || !hasMedia || !player) return
    if (player === mpvPlayer) { lyrics = Lyrics.build(null, trackKey); return }
    var title = Lyrics.cleanTitle(player.trackTitle || "")
    var artist = Lyrics.cleanArtist(player.trackArtist || "")
    // A video player often reports no artist; the title alone can still find
    // the song through /api/search, so only bail when both are missing.
    if (title === "") { lyrics = Lyrics.build(null, trackKey); return }
    var length = Math.round(player.length || 0)
    // LRCLIB only accepts duration 1..3600 and matches within ±2s; players
    // looping a video report absurd lengths that would poison the lookup.
    var durationPart = (length > 0 && length <= 3600)
      ? "&duration=" + length : ""
    lyricsSerial++
    lyricsGetProc.mySerial = lyricsSerial
    lyricsGetProc.running = false
    lyricsGetProc.command = [root.fetchScript, String(root.lyricsMaxBytes),
      "https://lrclib.net/api/get?artist_name=" + encodeURIComponent(artist)
        + "&track_name=" + encodeURIComponent(title)
        + (player.trackAlbum ? "&album_name=" + encodeURIComponent(String(player.trackAlbum)) : "")
        + durationPart,
      "-A", root.lyricsUA, "-H", "Accept: application/json"]
    lyricsGetProc.running = true
  }
  Timer { id: lyricsDebounce; interval: 800; onTriggered: root.fetchLyrics() }
  function adoptLyrics(raw) {
    lyrics = Lyrics.build(Lyrics.isRecord(raw) ? raw : null, trackKey)
    syncPosition()
  }
  function handleGetLyrics(text) {
    if (lyricsGetProc.mySerial !== lyricsSerial) return
    var rec = null
    try { rec = JSON.parse(text) } catch (e) { rec = null }
    if (Lyrics.isRecord(rec)) { adoptLyrics(rec); return }
    if (!hasMedia || !player) { lyrics = Lyrics.build(null, trackKey); return }
    var title = Lyrics.cleanTitle(player.trackTitle || "")
    var artist = Lyrics.cleanArtist(player.trackArtist || "")
    lyricsSerial++
    lyricsSearchProc.mySerial = lyricsSerial
    lyricsSearchProc.running = false
    lyricsSearchProc.command = [root.fetchScript, String(root.lyricsMaxBytes),
      "https://lrclib.net/api/search?artist_name=" + encodeURIComponent(artist)
        + "&track_name=" + encodeURIComponent(title),
      "-A", root.lyricsUA, "-H", "Accept: application/json"]
    lyricsSearchProc.running = true
  }
  function handleSearchLyrics(text) {
    if (lyricsSearchProc.mySerial !== lyricsSerial) return
    var list = null
    try { list = JSON.parse(text) } catch (e) { list = null }
    if (Array.isArray(list) && list.length > 0) {
      adoptLyrics(Lyrics.pickCandidate(list,
        player ? player.trackArtist || "" : "", player ? player.trackTitle || "" : "",
        player ? player.length || 0 : 0))
      return
    }
    // Last resort: the structured search missed (wrong artist metadata, a
    // channel name instead of the artist). Query the title alone, which
    // searches every field, and let the scorer filter the noise.
    if (!hasMedia || !player || lyricsQProc.mySerial === lyricsSerial) { lyrics = Lyrics.build(null, trackKey); return }
    var title = Lyrics.cleanTitle(player.trackTitle || "")
    if (title === "") { lyrics = Lyrics.build(null, trackKey); return }
    lyricsQProc.mySerial = lyricsSerial
    lyricsQProc.running = false
    lyricsQProc.command = [root.fetchScript, String(root.lyricsMaxBytes),
      "https://lrclib.net/api/search?q=" + encodeURIComponent(title),
      "-A", root.lyricsUA, "-H", "Accept: application/json"]
    lyricsQProc.running = true
  }
  function handleQLyrics(text) {
    if (lyricsQProc.mySerial !== lyricsSerial) return
    var list = null
    try { list = JSON.parse(text) } catch (e) { list = null }
    adoptLyrics(Array.isArray(list) ? Lyrics.pickCandidate(list,
      player ? player.trackArtist || "" : "", player ? player.trackTitle || "" : "",
      player ? player.length || 0 : 0) : null)
  }
  Process {
    id: lyricsGetProc
    property int mySerial: -1
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.handleGetLyrics(text) }
  }
  Process {
    id: lyricsSearchProc
    property int mySerial: -1
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.handleSearchLyrics(text) }
  }
  Process {
    id: lyricsQProc
    property int mySerial: -1
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.handleQLyrics(text) }
  }

  // ---- Takeover state. "" is idle; otherwise notif | volume | brightness |
  //      workspace | caps | charging | unplugged.
  property string takeover: ""
  property string tIcon: ""
  property string tAppName: ""
  property string tTitle: ""
  property string tBody: ""
  property real tValue: 0
  property bool keepToast: false
  property bool hovered: false
  property double lastHoverRefresh: 0
  property bool peek: false
  property bool forcedOpen: false
  property bool settingsMenuOpen: false
  property string settingsFocus: batteryPresent ? "battery" : "wifi"
  property string pendingSettingsFocus: batteryPresent ? "battery" : "wifi"
  property bool menuSwitching: false
  readonly property var menuSections: {
    var sections = ["wifi", "bluetooth", "weather", "clocks", "agents", "notifications", "clipboard", "timer", "overlay"]
    // The Displays section only exists while several displays are attached;
    // with one screen there is nothing to choose between.
    if (monitorCount > 1) sections.push("displays")
    if (batteryPresent) sections.unshift("battery")
    return sections
  }
  property bool pendingLyricsPage: false
  property bool settingsContextOpen: false
  property string settingsContextKind: ""
  property var settingsContextRow: null
  property real settingsContextX: 0
  property real settingsContextY: 0
  property bool wifiPromptOpen: false
  property string wifiPromptSsid: ""
  property string wifiPromptPassword: ""
  property string wifiPromptIdentity: ""
  property bool wifiPromptEnterprise: false
  property bool wifiPromptBusy: false
  property string wifiPromptError: ""
  property int page: 0
  // Launcher: the pill becomes a search field for apps, files, folders and
  // the web. Opened by Super+Alt+Space through the `launcher` IPC command.
  property bool launcherOpen: false
  readonly property bool spriteSuppressedByMenu: settingsMenuOpen || trayMenuOpen
    || menuSwitching || wifiPromptOpen || settingsContextOpen || launcherOpen
  property string launcherQuery: ""
  property int launcherIndex: 0
  property bool launcherSearching: false
  property var launcherFileResults: []
  property var launcherCommands: []
  property var launcherMenuBaseItems: []
  property var launcherMenuExtensionItems: []
  property bool launcherMenuBaseLoaded: false
  property bool launcherMenuExtensionLoaded: false
  property bool launcherMenuLanguageLoaded: false
  property bool launcherMenuCatalogLoaded: false
  property string launcherMenuLanguage: "en"
  property var launcherMenuCatalog: ({})
  property bool launcherMenuLoaded: false
  property bool launcherMenuView: false
  property string launcherMenuMode: "menu"
  property string launcherMenuActive: "root"
  property var launcherMenuStack: []
  property var launcherMenuItemsById: ({})
  property var launcherMenuItemOrder: []
  property var launcherMenuWhen: ({})
  property var launcherMenuChecked: ({})
  property var launcherMenuDisabled: ({})
  property bool launcherMenuGuardsReady: false
  property bool launcherMenuGuardsPending: false
  property bool launcherMenuAltHeld: false
  property var launcherMenuProvidersLoaded: ({})
  property var launcherMenuProviderQueue: []
  property var launcherKeybindings: []
  property bool launcherKeybindingsLoaded: false
  property var launcherSearchProc: null
  property int launcherSearchSerial: 0
  readonly property real launcherWidth: root.launcherMenuView ? 520 : 640
  readonly property real launcherHeight: root.launcherMenuView ? 500 : 420
  readonly property bool expanded: !menuSwitching
    && (hovered || (peek && !(fullscreenActive && fullscreenTuck)) || forcedOpen
        || settingsMenuOpen || trayMenuOpen || wifiPromptOpen || launcherOpen)
  Timer { id: forcedTimer; interval: 30000; onTriggered: root.forcedOpen = false }
  Timer {
    id: settingsMenuSwitchTimer
    interval: 350
    onTriggered: {
      root.settingsFocus = root.pendingSettingsFocus
      root.menuSwitching = false
      if (root.pendingLyricsPage) {
        root.pendingLyricsPage = false
        root.page = root.lyricsPage
        root.forcedOpen = true
      } else {
        root.settingsMenuOpen = true
      }
    }
  }
  onForcedOpenChanged: if (forcedOpen) { forcedTimer.restart(); leaveTimer.stop() }

  function showTakeover(kind, icon, title, body, value, ms) {
    // Nothing takes the pill from under the cursor; the card already shows it.
    if (hovered || forcedOpen || settingsMenuOpen || trayMenuOpen || launcherOpen) return
    takeover = kind; tIcon = icon; tTitle = title; tBody = body; tValue = value
    if (kind !== "notif") keepToast = false
    takeTimer.interval = ms
    takeTimer.restart()
  }
  function endTakeover() {
    takeover = ""
    takeTimer.stop()
    if (keepToast) { keepToast = false; toastKill.restart() }
    applyLyricsTakeover()
  }
  // The launcher holds exclusive keyboard focus, so a window picked from it is
  // focused after the layer surface lets go; otherwise the compositor restores
  // the window that was focused before the launcher opened.
  property var pendingWindowFocus: null
  Timer {
    id: windowFocusTimer
    interval: 160
    onTriggered: {
      var win = root.pendingWindowFocus
      root.pendingWindowFocus = null
      root.focusWindow(win)
    }
  }
  Timer { id: takeTimer; onTriggered: root.endTakeover() }
  Timer { id: peekTimer; interval: 3000; onTriggered: root.peek = false }
  Timer {
    id: leaveTimer
    interval: (root.settingsMenuOpen || root.trayMenuOpen) ? 700 : (root.expanded ? 500 : 250)
    onTriggered: {
      if (root.wifiPromptOpen && root.wifiPromptBusy) return
      root.hovered = false
      root.forcedOpen = false
      root.applyLyricsTakeover()
      if (root.settingsMenuOpen) root.closeSettingsMenu()
      if (root.trayMenuOpen) root.closeTrayMenu()
    }
  }
  Timer {
    id: pageResetTimer
    interval: 350
    onTriggered: if (!root.hovered) root.page = 0
  }
  // Layer-shell hover can go stale; while expanded, ask Hyprland where the
  // pointer really is and start the leave grace when it has left the zone.
  Process {
    id: cursorPosProc
    command: ["hyprctl", "-j", "cursorpos"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.hovered) return
        var px = NaN, py = NaN
        try { var p = JSON.parse(text); px = Number(p.x); py = Number(p.y) } catch (e) { return }
        if (!isFinite(px) || !isFinite(py) || !win.screen || win.width <= 0) return
        var originX = win.screen.x + (win.screen.width - win.width) / 2
        var originY = win.screen.y
        var inside = px >= originX + hitZone.x && px <= originX + hitZone.x + hitZone.width
          && py >= originY + hitZone.y && py <= originY + hitZone.y + hitZone.height
        if (inside) leaveTimer.stop()
        else if (!leaveTimer.running) leaveTimer.start()
      }
    }
  }
  Timer {
    id: cursorPosWatch
    interval: 1000
    repeat: true
    running: root.hovered && root.autoHide
    onTriggered: if (!cursorPosProc.running) cursorPosProc.running = true
  }

  property string lastTrack: ""
  readonly property string trackKey: hasMedia ? (player.trackTitle + "|" + player.trackArtist) : ""
  onTrackKeyChanged: {
    if (lyricsEnabled && trackKey !== "") {
      lyricsSerial++
      lyricsGetProc.running = false
      lyricsSearchProc.running = false
      lyricsQProc.running = false
      lyrics = null
      lyricsDebounce.restart()
    }
    if (trackKey !== "" && trackKey !== lastTrack && playing && !lyricsOverlayWaiting) peekPop(3000)
    lastTrack = trackKey
    syncPosition()
  }
  // ---- Notifications: eavesdrop on the session bus. A notification with
  //      actions keeps the shell's toast alive until the card closes.
  property int nStage: 0
  property var nStrings: []
  property bool nInString: false
  property string nStringBuf: ""
  function pushNotificationString(val) {
    if (root.nStage === 1) {
      root.nStrings.push(val.slice(0, 512))
      if (root.nStrings.length === 4) root.nStage = 2
    }
  }
  Process {
    id: dbusMon
    running: true
    command: ["dbus-monitor", "--session", "interface='org.freedesktop.Notifications',member='Notify'"]
    stdout: SplitParser {
      onRead: function(line) {
        if (line.indexOf("method call") === 0) {
          if (line.indexOf("member=Notify") !== -1) {
            root.nStage = 1
            root.nStrings = []
            root.nInString = false
            root.nStringBuf = ""
          }
          return
        }
        if (root.nStage === 0) return
        if (root.nInString) {
          if (/"$/.test(line) && !/\\"$/.test(line)) {
            root.nInString = false
            if (root.nStringBuf.length < 512) root.nStringBuf += " " + line.slice(0, -1)
            root.pushNotificationString(root.nStringBuf)
            root.nStringBuf = ""
          } else if (root.nStringBuf.length < 512) {
            root.nStringBuf += " " + line
          }
          return
        }
        var t = line.trim()
        if (root.nStage === 2) { if (t === "array [") root.nStage = 3; return }
        if (root.nStage === 3 && t === "]") { root.nStage = 0; root.finishNotification(); return }
        var m = line.match(/^\s*string "(.*)"$/)
        if (m) { root.pushNotificationString(m[1]); return }
        var open = line.match(/^\s*string "(.*)$/)
        if (open) { root.nInString = true; root.nStringBuf = open[1].slice(0, 512) }
      }
    }
  }
  // ---- Notification history: everything seen this session, merged with the
  //      notification service's own 24-hour history file. The service writes
  //      a row to history.json when its card closes, silenced ones included,
  //      so the file follows it here and the two copies dedupe by content.
  property var memoryNotifications: []
  property int notifNavIndex: -1
  // The bell chip badges notifications that arrived after the history was
  // last opened. The marker persists in Island's own state file; on first
  // run (no file) everything already archived counts as read.
  property double notifLastSeen: -1
  // Deletions are remembered here, in Island's own state file, instead of
  // editing the services' archives (their writers would overwrite that).
  property var notifHiddenKeys: []
  FileView {
    id: notifSeenFile
    path: root.stateDir + "/omarchy/oma-island-notifications.json"
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { parsed = null }
      var parsedSeen = parsed && isFinite(Number(parsed.lastSeen)) ? Number(parsed.lastSeen) : -1
      var seen = Math.max(parsedSeen, root.notifLastSeen)
      if (seen < 0) seen = Date.now() / 1000
      if (seen !== root.notifLastSeen) root.notifLastSeen = seen
      if (parsed && typeof parsed === "object") {
        // This file is watched and written by the Island itself: a save reloads
        // it. Only replace a value when the file really holds something else,
        // or every save would hand every binding a fresh array/object and the
        // notifications menu's entries handler would save again in a loop.
        var hidden = Array.isArray(parsed.hidden)
          ? parsed.hidden.map(String).filter(function(k) { return k !== "" }).slice(-1000) : []
        if (!Settings.equal(root.notifHiddenKeys, hidden)) root.notifHiddenKeys = hidden
        if (Array.isArray(parsed.clipHidden)) {
          var clipHidden = parsed.clipHidden.map(String)
            .filter(function(k) { return k !== "" }).slice(-1000)
          if (!Settings.equal(root.clipHiddenKeys, clipHidden)) root.clipHiddenKeys = clipHidden
        }
        if (Array.isArray(parsed.clipPinned)) {
          var clipPinned = parsed.clipPinned.map(String)
            .filter(function(k) { return k !== "" }).slice(-1000)
          if (!Settings.equal(root.clipPinnedKeys, clipPinned)) root.clipPinnedKeys = clipPinned
        }
        if (Array.isArray(parsed.btPinned)) {
          var btPinned = parsed.btPinned.map(function(a) { return BluetoothModel.normalizeAddress(a) })
            .filter(function(a) { return a !== "" }).slice(-200)
          if (!Settings.equal(root.btPinnedAddresses, btPinned)) root.btPinnedAddresses = btPinned
        }
        if (parsed.btRecent && typeof parsed.btRecent === "object") {
          var btRecent = {}
          var btKeys = Object.keys(parsed.btRecent).slice(-200)
          for (var bi = 0; bi < btKeys.length; bi++) {
            var ba = BluetoothModel.normalizeAddress(btKeys[bi])
            var bv = Number(parsed.btRecent[btKeys[bi]])
            if (ba !== "" && isFinite(bv) && bv > 0) btRecent[ba] = bv
          }
          if (!Settings.equal(root.btRecentAt, btRecent)) root.btRecentAt = btRecent
        }
        if (parsed.clipSeen && typeof parsed.clipSeen === "object") {
          var clipSeen = {}
          for (var csk in parsed.clipSeen) {
            var csv = Number(parsed.clipSeen[csk])
            if (csk !== "" && isFinite(csv) && csv > 0) clipSeen[csk] = csv
          }
          if (!Settings.equal(root.clipSeenAt, clipSeen)) root.clipSeenAt = clipSeen
        }
        if (typeof parsed.lyricsOverlay === "boolean")
          root.lyricsOverlayOn = parsed.lyricsOverlay
        if (parsed.lyricsOffsets && typeof parsed.lyricsOffsets === "object") {
          var offsets = {}
          var offsetKeys = Object.keys(parsed.lyricsOffsets).slice(-200)
          for (var oi = 0; oi < offsetKeys.length; oi++) {
            var ov = Lyrics.clampOffset(parsed.lyricsOffsets[offsetKeys[oi]])
            if (ov !== 0) offsets[offsetKeys[oi]] = ov
          }
          if (!Settings.equal(root.lyricsOffsets, offsets)) root.lyricsOffsets = offsets
        }
        if (typeof parsed.preferWired === "boolean") {
          root.preferWired = parsed.preferWired
          if (root.preferWired) Qt.callLater(function() { root.refreshNetworkInfo(true) })
        }
        if (parsed.timer && typeof parsed.timer === "object" && !root.timerEndAt) {
          var t = parsed.timer
          var focusMinutes = SystemModel.durationMinutes(Math.round(Number(t.duration) / 60))
          if (focusMinutes > 0) {
            root.timerFocusDuration = focusMinutes * 60
            root.timerMinutesText = String(focusMinutes)
          }
          root.timerPomodoro = t.pomodoro === true
          root.timerSilence = t.silence !== false
          root.timerPhase = t.phase === "break" ? "break" : "focus"
          root.timerDuration = root.timerPhase === "break" ? 300 : root.timerFocusDuration
          root.timerRemaining = root.timerDuration
          if (t.running === true && isFinite(Number(t.endAt)) && Number(t.endAt) > Date.now()) {
            root.timerEndAt = Number(t.endAt)
            root.timerRemaining = Math.max(0, Math.round((root.timerEndAt - Date.now()) / 1000))
            root.timerRunning = true
          } else if (t.running === true) {
            root.timerRemaining = 0
          } else if (isFinite(Number(t.remaining)) && Number(t.remaining) > 0
                     && Number(t.remaining) <= root.timerDuration) {
            root.timerRemaining = Math.round(Number(t.remaining))
          }
        }
        if (!root.shutdownEndAt && isFinite(Number(parsed.shutdownAt))
            && Number(parsed.shutdownAt) > Date.now()) {
          var shutdownPreset = SystemModel.durationMinutes(parsed.shutdownPreset)
          root.shutdownEndAt = Number(parsed.shutdownAt)
          root.shutdownPreset = shutdownPreset > 0 ? shutdownPreset : 30
          root.shutdownMinutesText = String(root.shutdownPreset)
          root.shutdownRemaining = SystemModel.secondsUntil(root.shutdownEndAt, Date.now())
        }
      }
    }
    onLoadFailed: root.notifLastSeen = Math.max(root.notifLastSeen, Date.now() / 1000)
  }
  function unreadNotificationCount() {
    if (notifLastSeen < 0) return 0
    var count = 0
    var entries = notificationEntries
    for (var i = 0; i < entries.length; i++)
      if (entries[i].ts > notifLastSeen) count++
    return count
  }
  readonly property int notifUnread: unreadNotificationCount()
  function saveIslandState() {
    if (notifLastSeen < 0) return
    var data = JSON.stringify({
      lastSeen: Math.round(notifLastSeen * 1000) / 1000,
      hidden: notifHiddenKeys,
      clipHidden: root.clipHiddenKeys,
      clipPinned: root.clipPinnedKeys,
      clipSeen: root.clipSeenAt,
      btPinned: root.btPinnedAddresses,
      btRecent: root.btRecentAt,
      lyricsOverlay: root.lyricsOverlayOn,
      lyricsOffsets: root.lyricsOffsets,
      preferWired: root.preferWired,
      timer: {
        duration: root.timerFocusDuration,
        phase: root.timerPhase,
        remaining: root.timerRemaining,
        running: root.timerRunning,
        endAt: Math.round(root.timerEndAt || 0),
        pomodoro: root.timerPomodoro,
        silence: root.timerSilence
      },
      shutdownAt: Math.round(root.shutdownEndAt || 0),
      shutdownPreset: root.shutdownPreset
    })
    if (data !== notifSeenFile.text()) notifSeenFile.setText(data)
  }
  function markNotificationsRead() {
    // Nothing unread means nothing to advance: writing the file anyway (and
    // reloading it, since this FileView watches its own state file) is pure
    // churn while the notifications section is open. Count straight from the
    // entries so this does not depend on when the notifUnread binding updates.
    if (notifLastSeen >= 0 && unreadNotificationCount() === 0) return
    var target = Math.max(Date.now() / 1000, notifLastSeen)
    if (notificationEntries.length > 0) target = Math.max(target, notificationEntries[0].ts)
    if (target !== notifLastSeen) {
      notifLastSeen = target
      saveIslandState()
    }
  }
  function hideNotification(entry) {
    var id = NotificationModel.entryId(entry)
    if (id === "" || notifHiddenKeys.indexOf(id) >= 0) return
    notifHiddenKeys = notifHiddenKeys.concat([id]).slice(-1000)
    saveIslandState()
    if (String(entry.key || "").indexOf("session-") === 0)
      memoryNotifications = memoryNotifications.filter(function(e) { return e.key !== entry.key })
  }
  function clearNotificationHistory() {
    var ids = notificationEntries.map(function(e) { return NotificationModel.entryId(e) })
      .filter(function(k) { return k !== "" })
    if (ids.length === 0) return
    notifHiddenKeys = notifHiddenKeys.concat(ids).slice(-1000)
    memoryNotifications = []
    notifNavIndex = -1
    saveIslandState()
  }
  onNotificationEntriesChanged: if (settingsMenuOpen && settingsFocus === "notifications") markNotificationsRead()
  property var notificationHistoryEntries: []
  // The notification center plugin archives into its own store and keeps it
  // for thirty days; when it is not installed the file is simply absent.
  property var notificationArchiveEntries: []
  readonly property var notificationEntries: {
    var merged = NotificationModel.mergeNormalized(
      root.memoryNotifications,
      root.notificationHistoryEntries.concat(root.notificationArchiveEntries), 100)
    return merged.filter(function(e) {
      return root.notifHiddenKeys.indexOf(NotificationModel.entryId(e)) < 0
    })
  }
  FileView {
    id: notifHistoryFile
    path: root.stateDir + "/omarchy/notifications/history.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.notificationHistoryEntries =
      NotificationModel.parseHistory(text(), Date.now() / 1000, 100)
    onLoadFailed: root.notificationHistoryEntries = []
    onFileChanged: reload()
  }
  FileView {
    id: notifArchiveFile
    path: root.stateDir + "/omarchy-notification-center/archive.jsonl"
    watchChanges: true
    printErrors: false
    onLoaded: root.notificationArchiveEntries =
      NotificationModel.parseHistory(text(), Date.now() / 1000, 100, 30 * 86400)
    onLoadFailed: root.notificationArchiveEntries = []
    onFileChanged: reload()
  }
  function recordNotification(entry) {
    var clean = NotificationModel.normalizeEntry(entry)
    if (!clean) return
    root.memoryNotifications = [clean].concat(root.memoryNotifications).slice(0, 50)
  }
  function finishNotification() {
    var s = nStrings
    if (s[0] === "omarchy-action" || (s[2] === "" && s[3] === "")) return
    recordNotification({
      key: "session-" + Date.now(), app: s[0], appIcon: s[1],
      summary: s[2], body: s[3], source: s[0], urgency: 1, ts: Date.now() / 1000
    })
    if (stDnd) return
    if (hovered || forcedOpen || settingsMenuOpen || trayMenuOpen || launcherOpen) return
    tAppName = BatteryModel.notificationText(s[0], 128)
    tIcon = BatteryModel.safeIconName(s[1])
    showTakeover("notif", "", BatteryModel.notificationText(s[2], 512),
      BatteryModel.notificationText(s[3], 1024), 0, 8000)
    keepToast = true
  }
  function dismissNotification() {
    keepToast = false
    endTakeover()
    Quickshell.execDetached(["omarchy-shell", "-q", "notifications", "dismissOne"])
  }
  readonly property string notificationIconSource: {
    var icon = BatteryModel.safeIconName(tIcon)
    return icon ? Quickshell.iconPath(icon, true) : ""
  }
  Process { id: killProc; command: ["omarchy-shell", "-q", "notifications", "dismissOne"] }
  Timer { id: toastKill; interval: 60; onTriggered: if (!killProc.running) killProc.running = true }

  // Open windows with the ids a notification can be matched by, pid included.
  function notificationWindows() {
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      if (!toplevel) continue
      var wayland = toplevel.wayland
      var ipc = toplevel.lastIpcObject || {}
      var appId = String((wayland && wayland.appId) || ipc["class"] || "").trim()
      var address = String(toplevel.address || ipc.address || "").trim()
      if (!address) continue
      var workspace = toplevel.workspace || null
      var entry = appId !== "" ? desktopEntryForAppId(appId) : null
      var focusOrder = Number(ipc.focusHistoryID)
      out.push({
        address: address,
        minimized: !!workspace && String(workspace.name || "") === "special:minimized",
        appId: appId,
        key: entry && String(entry.id || "") !== "" ? String(entry.id) : appId,
        label: String((entry && entry.name) || (wayland && wayland.title) || ipc.title || appId),
        title: String((wayland && wayland.title) || ipc.title || ""),
        pid: Number(ipc.pid) || 0,
        focusOrder: isNaN(focusOrder) ? 9999 : focusOrder
      })
    }
    return out
  }
  // The source app's icon for a history row, resolved like an Apps row icon.
  // Empty when nothing names the app, so the row draws its initial instead.
  // Row icons resolve through the app library (index lookups, themed path
  // probes) and recompute for every row on every entries change, so cache
  // the final URL per app/icon/theme revision. The holder is mutated in
  // place, never reassigned, so calling this from bindings cannot loop
  // them (see desktopEntryForAppId).
  property var notifIconCache: ({
    appLibrary: null, applications: null, themeRevision: "", values: ({}), count: 0
  })
  function notificationRowIcon(entry) {
    if (!entry) return ""
    var lib = root.shell ? root.shell.appLibrary : null
    var applications = DesktopEntries.applications ? DesktopEntries.applications.values : []
    var themeRevision = String(lib && lib.themeRevision !== undefined ? lib.themeRevision : 0)
    var cache = root.notifIconCache
    if (cache.appLibrary !== lib || cache.applications !== applications
        || cache.themeRevision !== themeRevision) {
      cache.appLibrary = lib
      cache.applications = applications
      cache.themeRevision = themeRevision
      cache.values = ({})
      cache.count = 0
    }
    var key = JSON.stringify([
      String(entry.appIcon || ""), String(entry.app || ""), String(entry.source || "")
    ])
    if (key in cache.values) return cache.values[key]
    var url = notificationRowIconUncached(entry)
    if (cache.count >= 512) {
      cache.values = ({})
      cache.count = 0
    }
    cache.values[key] = url
    cache.count++
    return url
  }
  function notificationRowIconUncached(entry) {
    if (!entry) return ""
    var iconName = String(entry.appIcon || "").trim()
    if (iconName.indexOf("/") === 0) return "file://" + iconName
    if (iconName.indexOf("image://qsimage/") === 0 || iconName.indexOf("image://icon/") === 0)
      iconName = iconName.slice(iconName.indexOf("/", 8) + 1)
    var safe = BatteryModel.safeIconName(iconName)
    var desktop = safe !== "" ? desktopEntryForAppId(safe) : null
    if (!desktop) desktop = desktopEntryForAppId(entry.app) || desktopEntryForAppId(entry.source)
    if (!desktop && safe === "") return ""
    return runningAppIcon(desktop, safe !== "" ? safe : String(desktop.id || ""))
  }
  // Open a notification's source the way its own card would: its --exec
  // command, its window, its site, or its app.
  function activateNotification(entry) {
    if (!entry) return
    closeSettingsMenu()
    var argv = NotificationModel.parseExecArgv(entry.execArgv)
    if (argv) { Quickshell.execDetached(argv); return }
    var win = NotificationModel.findWindow(entry, notificationWindows())
    if (win) {
      pendingWindowFocus = win
      windowFocusTimer.restart()
      return
    }
    var host = NotificationModel.hostnameOf(entry.source)
    if (host) {
      Quickshell.execDetached(["omarchy", "launch", "browser", "https://" + host + "/"])
      return
    }
    if (entry.link && LauncherModel.isUrl(entry.link)) {
      Quickshell.execDetached(["omarchy", "launch", "browser", LauncherModel.normalizeUrl(entry.link)])
      return
    }
    var desktop = desktopEntryForAppId(entry.appIcon)
      || desktopEntryForAppId(entry.app) || desktopEntryForAppId(entry.source)
    var lib = root.shell ? root.shell.appLibrary : null
    if (desktop && lib && typeof lib.launch === "function") {
      lib.launch(desktop.id, desktop.name)
      return
    }
    if (desktop && String(desktop.id || "") !== "") {
      Quickshell.execDetached(["gtk-launch", String(desktop.id).replace(/\.desktop$/, "") + ".desktop"])
      return
    }
    if (String(entry.app || "") !== "")
      Quickshell.execDetached(["omarchy-hyprland-focus-app", String(entry.app)])
  }

  // ---- Volume
  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }
  // Output devices for the controls page picker, current default first.
  readonly property var audioSinks: {
    var values = Pipewire.nodes ? Pipewire.nodes.values : []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var node = values[i]
      if (!node || !node.isSink || node.isStream) continue
      out.push(node)
    }
    var current = Pipewire.defaultAudioSink
    out.sort(function(a, b) {
      var ad = current && a.id === current.id ? 0 : 1
      var bd = current && b.id === current.id ? 0 : 1
      if (ad !== bd) return ad - bd
      var an = String(a.description || a.nickname || a.name || "")
      var bn = String(b.description || b.nickname || b.name || "")
      return an < bn ? -1 : an > bn ? 1 : 0
    })
    return out
  }
  readonly property int audioSinkListHeight: audioSinks.length === 0 ? 0
    : 6 + audioSinks.length * 24 + (audioSinks.length - 1) * 2
  function setAudioSink(node) {
    if (!node) return
    try { Pipewire.preferredDefaultAudioSink = node }
    catch (e) { Quickshell.execDetached(["wpctl", "set-default", String(node.id)]) }
  }
  // Input devices for the controls page picker, current default first.
  readonly property var audioSources: {
    var values = Pipewire.nodes ? Pipewire.nodes.values : []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var node = values[i]
      if (!node || node.isSink || node.isStream) continue
      if (String(node.name || "") === "quickshell") continue
      var mediaClass = String((node.properties && node.properties["media.class"]) || "")
      if (mediaClass !== "Audio/Source") continue
      out.push(node)
    }
    var current = Pipewire.defaultAudioSource
    out.sort(function(a, b) {
      var ad = current && a.id === current.id ? 0 : 1
      var bd = current && b.id === current.id ? 0 : 1
      if (ad !== bd) return ad - bd
      var an = String(a.description || a.nickname || a.name || "")
      var bn = String(b.description || b.nickname || b.name || "")
      return an < bn ? -1 : an > bn ? 1 : 0
    })
    return out
  }
  readonly property int audioSourceListHeight: audioSources.length === 0 ? 0
    : 6 + audioSources.length * 24 + (audioSources.length - 1) * 2
  function setAudioSource(node) {
    if (!node) return
    try { Pipewire.preferredDefaultAudioSource = node }
    catch (e) { Quickshell.execDetached(["wpctl", "set-default", String(node.id)]) }
  }
  // Per-app mixer: live PipeWire playback and capture streams. Each row shows
  // the owning app, a volume slider and a mute toggle, so a meeting or a loud
  // tab can be turned down without opening pavucontrol.
  readonly property var audioStreams: {
    var values = Pipewire.nodes ? Pipewire.nodes.values : []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var node = values[i]
      if (!node || !node.isStream) continue
      var props = node.properties || {}
      var mediaClass = String(props["media.class"] || "")
      var isInput = mediaClass === "Stream/Input/Audio"
      if (!isInput && mediaClass !== "Stream/Output/Audio") continue
      var app = String(props["application.name"] || props["node.description"] || node.name || "")
      if (app === "") app = isInput ? "Input" : "Application"
      out.push({
        node: node,
        app: app,
        isInput: isInput,
        appId: String(props["application.id"] || props["application.desktop"] || ""),
        pid: Number(props["application.process.id"]) || 0,
        icon: root.streamIcon(node, app)
      })
    }
    out.sort(function(a, b) {
      if (a.isInput !== b.isInput) return a.isInput ? 1 : -1
      var an = a.app.toLowerCase()
      var bn = b.app.toLowerCase()
      return an < bn ? -1 : an > bn ? 1 : 0
    })
    return out
  }
  function streamIcon(node, app) {
    var props = node && node.properties ? node.properties : {}
    var iconName = String(props["application.icon-name"] || "").trim()
    var id = iconName !== "" ? iconName : String(app || "")
    var entry = desktopEntryForAppId(id)
    return runningAppIcon(entry, id)
  }
  function activateAudioStream(stream) {
    if (!stream) return
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    var best = null
    var bestPidMatch = false
    var bestFocus = Infinity
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      if (!toplevel) continue
      var ipc = toplevel.lastIpcObject || {}
      var wayland = toplevel.wayland || null
      var windowPid = Number(ipc.pid || (wayland && wayland.pid)) || 0
      var pidMatch = stream.pid > 0 && windowPid === stream.pid
      var appId = String((wayland && wayland.appId) || ipc["class"] || "")
      var appMatch = appId !== "" && IslandMenus.mediaAppMatches(
        appId, stream.appId, stream.app)
      if (!pidMatch && !appMatch) continue
      var focus = Number(ipc.focusHistoryID)
      if (isNaN(focus)) focus = Infinity
      if (best === null || (pidMatch && !bestPidMatch)
          || (pidMatch === bestPidMatch && focus < bestFocus)) {
        best = {
          address: toplevel.address || ipc.address || "",
          minimized: !!toplevel.workspace && String(toplevel.workspace.name || "") === "special:minimized"
        }
        bestPidMatch = pidMatch
        bestFocus = focus
      }
    }
    if (best) {
      focusWindow(best)
      return
    }
    var desktop = desktopEntryForAppId(stream.appId) || desktopEntryForAppId(stream.app)
    var appLibrary = root.shell ? root.shell.appLibrary : null
    if (desktop && appLibrary && typeof appLibrary.launch === "function") {
      appLibrary.launch(desktop.id, desktop.name)
      return
    }
    if (desktop && String(desktop.id || "") !== "") {
      Quickshell.execDetached(["gtk-launch", String(desktop.id).replace(/\.desktop$/, "") + ".desktop"])
      return
    }
    if (stream.app) Quickshell.execDetached(["omarchy-hyprland-focus-app", stream.app])
  }
  readonly property var audioStreamNodes: {
    var out = []
    for (var i = 0; i < audioStreams.length; i++) out.push(audioStreams[i].node)
    return out
  }
  PwObjectTracker { objects: root.audioStreamNodes }
  readonly property var audioStreamRows: audioStreams.slice(0, 4)
  readonly property int audioStreamExtra: Math.max(0, audioStreams.length - 4)
  readonly property int audioStreamListHeight: audioStreams.length === 0 ? 0
    : 6 + 16 + audioStreamRows.length * 30 + (audioStreamRows.length - 1) * 2
      + (audioStreamExtra > 0 ? 20 : 0)
  readonly property real vol: sink && sink.audio ? sink.audio.volume : -1
  readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
  readonly property var source: Pipewire.defaultAudioSource
  PwObjectTracker { objects: root.source ? [root.source] : [] }
  readonly property real micVol: source && source.audio ? source.audio.volume : -1
  readonly property bool micMuted: source && source.audio ? source.audio.muted : false
  property bool volReady: false
  Timer { interval: 1500; running: true; onTriggered: root.volReady = true }
  onVolChanged: if (volReady && vol >= 0) showVolume()
  onMutedChanged: if (volReady) showVolume()
  function showVolume() {
    var v = muted ? 0 : vol
    showTakeover("volume", muted ? "󰝟" : (v < 0.34 ? "󰕿" : (v < 0.67 ? "󰖀" : "󰕾")),
      muted ? "Muted" : Math.round(v * 100) + "%", "", Math.min(1, v), 1400)
  }

  // ---- Brightness: discover the backlight device instead of assuming one.
  property string backlightPath: ""
  property real brightMax: 1
  property real lastBright: -1
  property real brightVal: 0
  Process {
    running: true
    command: ["sh", "-c", "ls -d /sys/class/backlight/* 2>/dev/null | head -1"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.backlightPath = text.trim() }
  }
  readonly property bool brightnessAvailable: backlightPath !== ""
  FileView {
    path: root.backlightPath === "" ? "" : root.backlightPath + "/max_brightness"
    onLoaded: {
      root.brightMax = Math.max(1, parseInt(text()))
      if (root.backlightPath !== "") brightFile.reload()
    }
  }
  FileView {
    id: brightFile
    path: root.backlightPath === "" ? "" : root.backlightPath + "/brightness"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var b = parseInt(text())
      root.brightVal = Math.min(1, Math.max(0, b / root.brightMax))
      var first = root.lastBright < 0
      var changed = b !== root.lastBright
      root.lastBright = b
      if (first || !changed) return
      root.showTakeover("brightness", "󰃠", Math.round(root.brightVal * 100) + "%", "", root.brightVal, 1400)
    }
  }

  // ---- Workspace switch
  property string lastWs: ""
  property string pendingWorkspaceToast: ""
  readonly property string wsName: Hyprland.focusedWorkspace ? String(Hyprland.focusedWorkspace.name) : ""
  Timer {
    id: workspaceToastTimer
    interval: 120
    onTriggered: {
      var name = root.pendingWorkspaceToast
      root.pendingWorkspaceToast = ""
      if (name !== "" && name === root.wsName && !root.fullscreenActive)
        root.showTakeover("workspace", "󰍹", name, "", 0, 1000)
    }
  }
  onWsNameChanged: {
    if (wsName === "") return
    if (lastWs !== "" && wsName !== lastWs) {
      fullscreenExitTimer.stop()
      fullscreenExitReveal = false
      pendingWorkspaceToast = wsName
      workspaceToastTimer.restart()
    }
    lastWs = wsName
  }

  // ---- Caps lock: the keyboard LED is the source of truth.
  property string capsPath: ""
  property int capsState: -1
  Process {
    running: true
    command: ["sh", "-c", "ls -d /sys/class/leds/*capslock 2>/dev/null | head -1"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.capsPath = text.trim() }
  }
  FileView {
    id: capsFile
    path: root.capsPath !== "" ? root.capsPath + "/brightness" : ""
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var v = parseInt(text()) > 0 ? 1 : 0
      var first = root.capsState < 0
      var changed = v !== root.capsState
      root.capsState = v
      if (first || !changed) return
      root.showTakeover("caps", "󰪛", v ? "Caps Lock On" : "Caps Lock Off", "", 0, 1200)
    }
  }

  // ---- Privacy: mic activity comes straight from Pipewire capture streams,
  //      filtered the same way the bar's microphone widget filters them — the
  //      shell's own level meters and a platform's always-recording processing
  //      are not an app using the microphone. The camera has no service of its
  //      own, so probe /dev/video holders.
  readonly property var audioNodes: Pipewire.nodes ? Pipewire.nodes.values : []
  readonly property var audioNodeNames: {
    var names = []
    for (var i = 0; i < audioNodes.length; i++)
      if (audioNodes[i] && audioNodes[i].name) names.push(String(audioNodes[i].name))
    return names
  }
  readonly property bool micOn: {
    for (var i = 0; i < audioNodes.length; i++) {
      var node = audioNodes[i]
      if (!node || !node.isStream || node.isSink !== false) continue
      if (Commons.AudioNodes.isShellLevelMeter(String(node.name || ""))) continue
      if (Commons.AudioNodes.platformHides(String(node.name || ""), audioNodeNames)) continue
      if (node.audio && node.audio.muted) continue
      return true
    }
    return false
  }
  property bool camOn: false
  Process {
    id: camProc
    command: ["sh", "-c", "fuser /dev/video* >/dev/null 2>&1"]
    onExited: function(code) { root.camOn = code === 0 }
  }
  Timer {
    interval: 3000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!camProc.running) camProc.running = true
  }

  // ---- Status: the bar's indicators, world clocks and weather.
  property bool stDnd: false
  property bool stNight: false
  property bool stAwake: false
  property bool stSudo: false
  property bool stRec: false
  property int stRem: 0
  property var clocks: []
  property var clockOffsets: []
  property var barClockZones: []
  property string weather: ""
  property var weatherReport: null
  property bool weatherLoading: false
  property bool weatherRefreshPending: false
  property bool weatherRequestTracking: false
  property string weatherRequestUrl: ""
  property string weatherRequestLocationQuery: ""
  property string weatherRequestCountry: ""
  property string weatherRequestUnit: ""
  property string weatherRequestLocale: ""
  property string weatherError: ""
  property string weatherLocationRaw: ""
  property string weatherUnit: ""
  property var agentRows: []
  property bool agentsLoading: false
  readonly property string usageDir: stateDir + "/omarchy/agents/usage"
  readonly property string weatherLocationQuery: IslandMenus.weatherLocationQuery(weatherLocationRaw)
  readonly property string weatherCountry: IslandMenus.weatherCountry(weatherLocationRaw)
  readonly property string weatherUrl: "https://wttr.in/" + weatherLocationQuery + "?format=j1"
  readonly property var configuredClockZones: settings && Array.isArray(settings.clocks)
    ? settings.clocks.filter(function(c) { return c && typeof c.tz === "string" && /^[A-Za-z0-9_+\-\/]+$/.test(c.tz) }).slice(0, 3) : []
  // The island's own clocks win; with none configured, follow the Elsewhen
  // widget already on the bar so the menu is never empty for no reason.
  readonly property var clockZones: configuredClockZones.length > 0 ? configuredClockZones : barClockZones
  readonly property var clockLabels: clockZones.map(function(c) { return String(c.label || c.tz.split("/").pop()) })
  readonly property bool weatherEnabled: !!(settings && settings.weather === true)
  readonly property string weatherMeasurementLocale:
    Quickshell.env("LC_ALL") || Quickshell.env("LC_MEASUREMENT") || Quickshell.env("LANG") || Qt.locale().name
  function weatherImperial(raw) {
    return IslandMenus.useImperial(weatherMeasurementLocale,
      weatherCountry || IslandMenus.weatherReportCountry(raw), weatherUnit)
  }
  function refreshWeatherIfShown() {
    if (root.weatherEnabled || (root.settingsMenuOpen && root.settingsFocus === "weather")) root.refreshWeather(true)
  }
  onWeatherUrlChanged: refreshWeatherIfShown()
  onWeatherCountryChanged: refreshWeatherIfShown()
  onWeatherUnitChanged: refreshWeatherIfShown()
  onWeatherEnabledChanged: refreshWeatherIfShown()
  readonly property var weatherDetails: {
    var r = weatherReport
    if (!r) return []
    return [
      { label: strings.t("weather.feels"), value: r.feels || "—" },
      { label: strings.t("weather.humidity"), value: r.humidity || "—" },
      { label: strings.t("weather.wind"), value: r.wind || "—" },
      { label: strings.t("weather.rain"), value: r.precip || "—" }
    ]
  }
  readonly property var weatherDays: weatherReport && Array.isArray(weatherReport.days) ? weatherReport.days : []
  readonly property string weatherMenuStatus: {
    if (!weatherReport) return weatherLoading ? strings.t("weather.updating") : (weatherError !== "" ? weatherError : "—")
    var status = (weatherReport.location !== "" ? weatherReport.location + " · " : "") + weatherReport.condition
    return weatherError !== "" ? status + " · " + weatherError : status
  }
  readonly property var clockRows: {
    var out = []
    var localOffset = -new Date().getTimezoneOffset()
    var now = clock.date
    out.push({
      label: strings.t("clocks.local"),
      time: Qt.formatTime(now, "HH:mm"),
      sub: Qt.formatDate(now, "ddd, d MMM"),
      offset: "", day: now.getHours() >= 6 && now.getHours() < 18
    })
    for (var i = 0; i < clockZones.length; i++) {
      var time = i < clocks.length ? String(clocks[i] || "") : ""
      out.push({
        label: clockLabels[i] || String(clockZones[i].tz).split("/").pop(),
        time: time,
        sub: clockZones[i].tz,
        offset: IslandMenus.offsetLabel(clockOffsets[i], localOffset),
        day: IslandMenus.isDayTime(time)
      })
    }
    return out
  }
  readonly property string clocksMenuStatus: clockZones.length > 0
    ? strings.tn("clocks.count", clockZones.length).arg(clockZones.length)
    : strings.t("clocks.empty")
  readonly property bool agentsAlert: IslandMenus.anyLimitNear(agentRows)
  readonly property string agentsMenuStatus: agentRows.length > 0
    ? strings.tn("agents.count", agentRows.length).arg(agentRows.length) + " · "
      + IslandMenus.formatTokens(IslandMenus.totalToday(agentRows)) + " " + strings.t("agents.today")
    : (agentsLoading ? strings.t("agents.reading") : strings.t("agents.empty"))
  readonly property var statusItems: [
    { kind: "dnd", label: "Silence notifications", glyph: "󰂛", on: stDnd, urgent: false },
    { kind: "night", label: "Night light", glyph: "󰔎", on: stNight, urgent: false },
    { kind: "awake", label: "Stay awake", glyph: "󰅶", on: stAwake, urgent: false },
    { kind: "sudo", label: "Passwordless sudo", glyph: "󰟵", on: stSudo, urgent: true },
    { kind: "rec", label: "Screen recording", glyph: "󰻂", on: stRec, urgent: true },
    { kind: "rem", label: "Reminders", glyph: "󰢌", on: stRem > 0, urgent: false }
  ]
  readonly property var privacyItems: [
    { glyph: "󰍬", on: micOn, tint: orange },
    { glyph: "󰄀", on: camOn, tint: green }
  ]
  readonly property int activeCount: statusItems.filter(function(i) { return i.on }).length
    + privacyItems.filter(function(i) { return i.on }).length

  function pressStatus(kind) {
    if (kind === "dnd") setDnd(!stDnd)
    else if (kind === "night") { stNight = !stNight; Quickshell.execDetached(["omarchy", "toggle", "nightlight"]) }
    else if (kind === "awake") { stAwake = !stAwake; Quickshell.execDetached(["omarchy", "toggle", "idle", "toggle"]) }
    else if (kind === "rem") Quickshell.execDetached(["omarchy-reminder", "-i"])
    else if (kind === "rec") {
      if (stRec) Quickshell.execDetached(["omarchy-capture-screenrecording", "--stop-recording"])
      else Quickshell.execDetached(["omarchy-menu", "toggle", "trigger.capture.screenrecord"])
    } else if (kind === "sudo") {
      if (stSudo) Quickshell.execDetached(["omarchy-sudo-passwordless", "--disable"])
      else Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "omarchy-sudo-passwordless"])
      sudoRecheck.restart()
    }
    statusRecheck.restart()
  }
  Timer { id: statusRecheck; interval: 1500; onTriggered: root.refreshStatus() }

  Process {
    id: statusProc
    command: [Qt.resolvedUrl("status.sh").toString().replace("file://", "")].concat(root.clockZones.map(function(c) { return c.tz }))
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var tz = []
        var offsets = []
        text.split("\n").forEach(function(l) {
          if (l.indexOf("rec=") === 0) root.stRec = l.slice(4) === "1"
          else if (l.indexOf("rem=") === 0) root.stRem = parseInt(l.slice(4)) || 0
          else if (l.indexOf("tz=") === 0) {
            var parts = l.slice(3).split("|")
            tz.push(parts[0] || "")
            offsets.push(parts[1] || "")
          }
          else if (l.indexOf("dnd=") === 0) root.stDnd = l.slice(4) === "on"
          else if (l.indexOf("night=") === 0) root.stNight = l.slice(6) === "true"
          else if (l.indexOf("awake=") === 0) root.stAwake = l.slice(6) === "true"
        })
        root.clocks = tz
        root.clockOffsets = offsets
      }
    }
  }
  Process {
    id: sudoProc
    command: ["omarchy-sudo-passwordless", "--active"]
    onExited: function(code) { root.stSudo = code === 0 }
  }
  FileView {
    id: weatherLocationFile
    path: (Quickshell.env("HOME") || root.homeDir) + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.weatherLocationRaw = text()
    onLoadFailed: root.weatherLocationRaw = ""
    onFileChanged: reload()
  }
  Process {
    id: weatherProc
    command: [root.fetchScript, String(root.weatherMaxBytes), root.weatherUrl]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyWeather(text)
    }
    onExited: {
      root.weatherLoading = false
      root.weatherRequestTracking = false
      if (root.weatherRefreshPending) {
        root.weatherRefreshPending = false
        Qt.callLater(function() { root.refreshWeather(true) })
      }
    }
  }
  function applyWeather(raw) {
    if (root.weatherRequestTracking
        && (root.weatherRequestUrl !== root.weatherUrl
          || root.weatherRequestLocationQuery !== root.weatherLocationQuery
          || root.weatherRequestCountry !== root.weatherCountry
          || root.weatherRequestUnit !== root.weatherUnit
          || root.weatherRequestLocale !== root.weatherMeasurementLocale)) return
    var report = null
    try { report = IslandMenus.parseWttrReport(raw, root.weatherImperial(raw), Date.now()) } catch (e) { report = null }
    if (report) {
      root.weatherReport = report
      root.weather = report.temp
      root.weatherError = ""
    } else {
      root.weatherError = strings.t("weather.unavailable")
    }
    root.weatherLoading = false
  }
  function refreshWeather(force) {
    if (weatherProc.running) {
      if (force) root.weatherRefreshPending = true
      return
    }
    if (!force && !root.weatherEnabled && !(root.settingsMenuOpen && root.settingsFocus === "weather")) return
    root.weatherRequestUrl = root.weatherUrl
    root.weatherRequestLocationQuery = root.weatherLocationQuery
    root.weatherRequestCountry = root.weatherCountry
    root.weatherRequestUnit = root.weatherUnit
    root.weatherRequestLocale = root.weatherMeasurementLocale
    root.weatherRequestTracking = true
    root.weatherLoading = true
    weatherProc.running = true
  }
  // Every stock-collector record is local; read it and start nothing. Keep
  // valid providers even when another file is absent, empty or mid-write.
  Process {
    id: agentsProc
    command: ["sh", "-c",
      "for file in \"$1\"/*.json; do [ -e \"$file\" ] || continue; rendered=$(jq -c . \"$file\" 2>/dev/null) && printf '%s\\n' \"$rendered\" || :; done | jq -s '.' 2>/dev/null",
      "sh", root.usageDir]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyAgents(text)
    }
    onExited: root.agentsLoading = false
  }
  function applyAgents(raw) {
    var rows = []
    try { rows = IslandMenus.parseAgents(raw) } catch (e) { rows = [] }
    root.agentRows = rows
    root.agentsLoading = false
  }
  function refreshAgents() {
    if (agentsProc.running) return
    root.agentsLoading = true
    agentsProc.running = true
  }
  function refreshStatus() { if (!statusProc.running) statusProc.running = true }
  Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refreshStatus() }
  Timer { interval: 1800000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refreshWeather(false) }
  Timer { interval: 300000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refreshAgents() }
  Timer {
    interval: 60000
    running: root.settingsMenuOpen && root.settingsFocus === "agents"
    repeat: true
    onTriggered: root.refreshAgents()
  }
  Timer { id: sudoRecheck; interval: 4000; onTriggered: if (!sudoProc.running) sudoProc.running = true }
  Component.onCompleted: {
    if (mpvWindow) queryMpvStatus()
    sudoProc.running = true
    refreshAgents()
    if (!shotProc.running) shotProc.running = true
    // Fetch Omarchy's command catalog before the launcher is opened: scanning
    // the installed command metadata takes long enough to otherwise show only
    // file and web results during the first search.
    if (!launcherCommandsProc.running) launcherCommandsProc.running = true
    // A player already loaded when the component completes does not emit a
    // track change, so look its lyrics up once here; later tracks arrive
    // through onTrackKeyChanged.
    if (lyricsEnabled && hasMedia) lyricsDebounce.restart()
  }
  function syncWifiScanner() {
    // Scanning on every hover churned NetworkManager for no visible gain;
    // saved and connected networks are known without it, and the Wi-Fi
    // section turns scanning on when it opens.
    if (wifiDevice) wifiDevice.scannerEnabled = settingsMenuOpen && settingsFocus === "wifi"
  }
  onHoveredChanged: {
    if (hovered) {
      pageResetTimer.stop()
      // Refreshing the full status probe on every hover entry spawned
      // several subprocesses right at hover-in; throttle to 10s (the
      // 30s background timer keeps it honest in between).
      var nowS = Date.now() / 1000
      if (nowS - lastHoverRefresh > 10) {
        lastHoverRefresh = nowS
        refreshStatus()
        if (!sudoProc.running) sudoProc.running = true
      }
    } else {
      // Resetting the page here retargeted the shrink mid-flight; let
      // the pill fold first, and cancel if the pointer returns quickly.
      pageResetTimer.restart()
    }
    syncWifiScanner()
  }
  onSettingsFocusChanged: {
    if (settingsFocus === "notifications") { notifNavIndex = -1; markNotificationsRead() }
    if (settingsFocus === "clipboard") {
      clipNavIndex = -1
      clipQuery = ""
      if (clipSearchInput) clipSearchInput.text = ""
      // Double-deferred so the search field wins focus over keyCatcher.
      Qt.callLater(function() { Qt.callLater(function() { if (clipSearchInput) clipSearchInput.forceActiveFocus() }) })
    }
    closeSettingsContext()
    syncWifiScanner()
    if (root.settingsFocus !== "bluetooth") {
      if (root.btAdapter) root.btAdapter.discovering = false
      root.btOwesStop = false
    }
  }

  // The passphrase goes in on stdin so it never shows up in the process list.
  Process {
    id: wifiConnectProc
    property string pendingPassword: ""
    property string errText: ""
    stdinEnabled: true
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: wifiConnectProc.errText = text }
    onStarted: {
      if (pendingPassword !== "") write(pendingPassword + "\n")
      pendingPassword = ""
    }
    onExited: function(code) {
      if (!root.wifiPromptBusy) return
      if (!root.hovered) {
        root.wifiPromptBusy = false
        root.closeSettingsMenu()
        return
      }
      if (code !== 0) {
        console.warn("island: wifi connect failed:", String(errText || "").trim())
        root.wifiConnectFailed()
        return
      }
      wifiVerifyProc.running = true
    }
  }
  Process {
    id: wifiVerifyProc
    property bool handled: false
    command: ["omarchy-network-wifi", "status", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (wifiVerifyProc.handled) return
        wifiVerifyProc.handled = true
        var ok = false
        try { ok = String(JSON.parse(text).ssid || "") === root.wifiPromptSsid } catch (e) {}
        if (ok) root.wifiConnectSucceeded()
        else root.wifiConnectFailed()
      }
    }
    onExited: function(code) {
      if (handled || code === 0) return
      handled = true
      root.wifiConnectFailed()
    }
    onRunningChanged: if (running) handled = false
  }

  // ---- System glance: /proc is read directly, only while page 2 is visible.
  property var cpuHist: []
  property real cpuNow: 0
  property int memNow: 0
  property real rxRate: 0
  property real txRate: 0
  property var lastCpu: null
  property var lastNet: null
  property double lastNetAt: 0
  readonly property int histLen: 24
  function pushHist(arr, v) {
    var next = arr.concat([v])
    return next.length > histLen ? next.slice(next.length - histLen) : next
  }
  function rate(bytes) { return SystemModel.rate(bytes) }
  FileView {
    id: statFile
    path: "/proc/stat"
    printErrors: false
    onLoaded: {
      var current = SystemModel.cpu(text())
      if (!current) return
      if (root.lastCpu) {
        root.cpuNow = SystemModel.cpuUsage(root.lastCpu, current)
        root.cpuHist = root.pushHist(root.cpuHist, root.cpuNow)
      }
      root.lastCpu = current
    }
  }
  FileView {
    id: memFile
    path: "/proc/meminfo"
    printErrors: false
    onLoaded: root.memNow = SystemModel.memory(text())
  }
  FileView {
    id: netFile
    path: "/proc/net/dev"
    printErrors: false
    onLoaded: {
      var n = SystemModel.network(text())
      var now = Date.now()
      if (root.lastNet && now > root.lastNetAt) {
        var secs = (now - root.lastNetAt) / 1000
        root.rxRate = Math.max(0, (n[0] - root.lastNet[0]) / secs)
        root.txRate = Math.max(0, (n[1] - root.lastNet[1]) / secs)
      }
      root.lastNet = n
      root.lastNetAt = now
    }
  }
  Timer {
    interval: 1500
    repeat: true
    running: root.expanded && root.page === 2
    triggeredOnStart: true
    onTriggered: { statFile.reload(); memFile.reload(); netFile.reload() }
  }
  // ---- Storage: every filesystem lsblk reports, refreshed only while the
  //      system card is up (plus once when it opens).
  property var driveRows: []
  Process {
    id: drivesProc
    command: ["lsblk", "-J", "-o", "NAME,PATH,SIZE,FSTYPE,FSUSED,FSAVAIL,FSUSE%,MOUNTPOINTS,RM,TYPE,MODEL,TRAN"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.driveRows = SystemModel.parseDrives(text)
    }
  }
  Timer {
    interval: 30000
    repeat: true
    running: root.expanded && root.page === 2
    triggeredOnStart: true
    onTriggered: if (!drivesProc.running) drivesProc.running = true
  }
  readonly property int drivesShown: Math.min(5, driveRows.length)
  readonly property real drivesShift: driveRows.length > 0
    ? 20 + drivesShown * 36 + Math.max(0, drivesShown - 1) * 4 : 0
  function storageGlyph(row) {
    return row && row.tran === "usb" ? "\u{F0A8B}" : "\u{F02DD}"
  }
  function storageRight(row) {
    if (!row) return ""
    if (row.mounted) {
      if (row.used && row.size) return row.used + " / " + row.size
      return row.pct !== null && row.pct !== undefined ? row.pct + "%" : row.size
    }
    return row.size + (row.fstype ? " · " + row.fstype : "")
  }
  function storageDetail(row) {
    if (!row) return ""
    if (row.mounted) {
      var parts = []
      if (row.model) parts.push(row.model)
      if (row.fstype) parts.push(row.fstype)
      if (row.mounts && row.mounts.length > 1)
        parts.push(strings.t("storage.moreMounts").arg(row.mounts.length - 1))
      return parts.join(" · ")
    }
    var out = strings.t("storage.notMounted")
    if (row.model) out += " · " + row.model
    return out
  }
  function storageTip(row) {
    if (!row) return ""
    var parts = []
    if (row.path || row.name) parts.push(row.path || row.name)
    if (row.model) parts.push(row.model)
    if (row.tran) parts.push(row.tran)
    if (row.fstype) parts.push(row.fstype)
    if (row.mounts && row.mounts.length) parts.push(row.mounts.join(", "))
    if (row.avail) parts.push(strings.t("storage.free").arg(row.avail))
    return parts.join(" · ")
  }
  // `omarchy-shell io.github.tringuyen.island <fn>`: drive and inspect
  // the island from scripts.
  ShellIpc {
    target: "io.github.tringuyen.island"
    function press(kind: string): string { root.pressStatus(kind); return "ok" }
    function media(action: string): string {
      var p = root.player
      if (!p) return "none"
      if (action === "prev") p.previous()
      else if (action === "next") p.next()
      else if (action === "repeat") root.toggleRepeat()
      else if (action === "pip") root.pipOn = !root.pipOn
      else p.togglePlaying()
      return "ok"
    }
    function pip(): string {
      var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
      for (var i = 0; i < values.length; i++) {
        var toplevel = values[i]
        if (!toplevel) continue
        var ipc = toplevel.lastIpcObject || {}
        if (Number(ipc.focusHistoryID) !== 0) continue
        var address = root.normalizeWindowAddress(toplevel.address || ipc.address || "")
        if (address === "") return "no-window"
        if (root.findPipToplevelByAddress(address) === null) return "unsupported"
        if (!root.hasAppPip(address)) root.toggleAppPip(address)
        return "ok"
      }
      return "no-window"
    }
    function expand(on: string): string { root.forcedOpen = on === "1"; return "ok" }
    function setOpacity(v: string): string {
      var f = parseFloat(v)
      if (isNaN(f)) return "invalid"
      root.saveOpacity(Math.max(0.3, Math.min(1, f)))
      return "ok"
    }
    function setPage(n: string): string { root.page = Math.max(0, Math.min(root.pageCount - 1, parseInt(n) || 0)); return "ok" }
    function menu(section: string): string {
      var s = String(section || "")
      if (root.menuSections.indexOf(s) < 0) return "invalid"
      root.toggleSettingsMenu(s)
      return root.settingsMenuOpen ? root.settingsFocus : "closed"
    }
    function lyrics(): string { return root.openLyricsPage() }
    function lyricsoverlay(): string {
      root.setLyricsOverlay(!root.lyricsOverlayOn)
      return root.lyricsOverlayOn ? "on" : "off"
    }
    function artbg(): string {
      return root.toggleArtBackground() ? "on" : "off"
    }
    function overlay(): string {
      return root.toggleSeasonalOverlay() ? (root.overlayEnabled ? "on" : "off") : "error"
    }
    function overlaypreset(id: string): string {
      var name = String(id || "")
      if (name === "custom") return root.selectOverlayCustom() ? name : "error"
      if (!Object.prototype.hasOwnProperty.call(OverlayModel.presets, name)) return "invalid"
      return root.selectOverlayPreset(name) ? name : "error"
    }
    function preferwired(): string {
      root.togglePreferWired()
      return root.preferWired ? "on" : "off"
    }
    function launcher(): string {
      root.toggleLauncher()
      return root.launcherOpen ? "open" : "closed"
    }
    function search(query: string): string {
      root.openLauncher(String(query || ""))
      return "ok"
    }
    function preview(kind: string): string {
      var k = String(kind || "")
      if (k === "charging" || k === "plug") {
        root.playChargingArrival()
        return root.takeover === "charging" ? "ok" : "suppressed"
      }
      if (k === "unplugged" || k === "battery") {
        root.chargeFill = root.batteryFraction
        root.showTakeover("unplugged", "", strings.t("battery.onBattery"), "", root.batteryFraction, 2400)
        return root.takeover === "unplugged" ? "ok" : "suppressed"
      }
      return "invalid"
    }
    function scroll(dir: string): string { root.scrollVolume(dir === "up" ? 1 : -1); return "ok" }
    function peekdesktop(): string { root.togglePeekDesktop(); return "ok" }
    function tray(action: string, id: string): string {
      if (String(action) !== "open") return "invalid"
      var items = root.trayItems
      for (var i = 0; i < items.length; i++) {
        if (String(items[i].id || "") === String(id || "")) {
          root.openTrayMenu(items[i])
          return root.trayMenuOpen ? "open" : "closed"
        }
      }
      return "not-found"
    }
    function context(kind: string, key: string): string {
      if (kind !== "wifi" && kind !== "bluetooth") return "invalid"
      var rows = kind === "wifi" ? root.wifiNetworkRows : root.bluetoothRows
      for (var i = 0; i < rows.length; i++) {
        var row = rows[i]
        var id = kind === "wifi" ? row.ssid : row.address
        if (String(id) === String(key || "")) {
          root.openSettingsContext(kind, row, 18, 54 + 16 + 2 + i * 27)
          return root.settingsContextOpen ? "open" : "closed"
        }
      }
      return "not-found"
    }
    function prompt(ssid: string): string {
      var rows = root.wifiNetworkRows
      for (var i = 0; i < rows.length; i++) {
        if (String(rows[i].ssid) === String(ssid || "")) {
          root.openWifiPrompt(rows[i])
          return root.wifiPromptOpen ? "open" : "closed"
        }
      }
      return "not-found"
    }
    function panel(name: string): string {
      var map = { wifi: "omarchy.network", network: "omarchy.network", bluetooth: "omarchy.bluetooth",
        volume: "omarchy.audio", audio: "omarchy.audio", ai: "omarchy.agents", agents: "omarchy.agents",
        power: "omarchy.power", display: "omarchy.monitor", monitor: "omarchy.monitor" }
      var target = map[String(name || "").toLowerCase()] || String(name || "")
      root.openPanel(target)
      return "ok"
    }
    function state(): string {
      return JSON.stringify({ dnd: root.stDnd, night: root.stNight, awake: root.stAwake, sudo: root.stSudo,
        rec: root.stRec, rem: root.stRem, media: root.hasMedia, playing: root.playing, weather: root.weather,
        mic: root.micOn, cam: root.camOn, caps: root.capsState, page: root.page, pos: root.pos, len: root.len,
        cpu: root.cpuNow, mem: root.memNow, rx: root.rxRate, tx: root.txRate, drives: root.driveRows,
        tip: root.tipText, tipPending: root.tipPending, tipCx: root.tipCx, clocks: root.clocks, takeover: root.takeover, expanded: root.expanded, w: root.targetW, h: root.targetH,
        lyrics: root.lyricsEnabled, lyricIdx: root.lyricIndex, lyricOffset: root.lyricsOffset, lyricLines: root.hasSyncedLines ? root.lyrics.lines.length : 0,
        spriteOn: root.spriteOn, spriteFrame: root.spriteFrame, spriteFrames: root.spriteFrames, spriteW: Math.round(root.spriteW), spriteSource: root.spriteSource, spriteGif: root.spriteIsGif,
        spriteGifFrame: spriteOverlayImage.visible ? spriteOverlayImage.currentFrame
          : (spriteImage ? spriteImage.currentFrame : 0),
        artBg: root.artBackdropOn,
        overlay: root.overlayEnabled, overlayAuto: root.overlayAuto,
        overlayPreset: root.overlayConfig.preset, overlayItems: root.overlayConfig.items,
        overlayCount: root.overlayCount, overlaySpeed: root.overlaySpeed, overlaySize: root.overlaySize,
        overlayOpacity: root.overlayOpacity,
        clipPurge: root.clipPurgeCandidates().length, clipSeen: Object.keys(root.clipSeenAt).length, clipPreview: root.clipPreviewSrc,
        pillW: Math.round(pill.width), pillY: Math.round(pill.y),
        wifi: root.wifiLabel, networkStatus: root.networkStatus, ethernet: root.wiredRows,
        preferWired: root.preferWired, uplink: (root.networkInfo && root.networkInfo.uplink) || null, tailscale: root.tailscaleInfo,
        bt: root.btLabel, bright: Math.round(Math.max(0, root.brightVal) * 100), tucked: root.tucked, home: root.desktopEmpty, peek: root.peek,
        fullscreen: root.fullscreenActive, fullscreenTuck: root.fullscreenTuck,
        shutdownAt: root.shutdownEndAt, shutdownPreset: root.shutdownPreset, shutdownRemain: root.shutdownRemaining,
        accessories: root.accessoryDevices.map(function(d) {
          return { name: root.accessoryName(d), type: UPowerDeviceType.toString(d.type), pct: root.accessoryPercent(d) }
        }),
        panel: root.panelOpen, hovered: root.hovered, forced: root.forcedOpen,
        settingsMenu: root.settingsMenuOpen, settingsFocus: root.settingsFocus,
        menuSwitching: root.menuSwitching, pendingSettingsFocus: root.pendingSettingsFocus,
        pendingLyricsPage: root.pendingLyricsPage, switchTimerRunning: settingsMenuSwitchTimer.running,
        settingsContext: root.settingsContextOpen, settingsKind: root.settingsContextKind,
        wifiPrompt: root.wifiPromptOpen, wifiPromptSsid: root.wifiPromptSsid,
         wifiPromptBusy: root.wifiPromptBusy, wifiPromptError: root.wifiPromptError,
         launcher: root.launcherOpen, launcherQuery: root.launcherQuery,
         launcherIndex: root.launcherIndex, launcherResults: root.launcherResults.length,
         launcherSearching: root.launcherSearching,
        launcherFiles: root.launcherFileResults.length,
        trayMenu: root.trayMenuOpen, trayTitle: root.trayMenuTitle, trayDepth: root.trayMenuDepth,
        tray: root.trayItems.map(function(t) { return String(t.id || "") }),
        zone: [Math.round(hitZone.x), Math.round(hitZone.y), Math.round(hitZone.width), Math.round(hitZone.height)],
        pillH: Math.round(pill.height),
        controls: root.panelControls.map(function(c) { return c.id }),
        widgets: root.barWidgets.map(function(w) { return w.id }),
        apps: root.appRowItems.map(function(a) { return a.label }),
        openWindows: root.launcherWindowItems.length,
        notifications: root.notificationEntries.length, notifUnread: root.notifUnread,
        audioStreams: root.audioStreams.map(function(s) { return { app: s.app, input: s.isInput, vol: s.node.audio ? s.node.audio.volume : -1, muted: s.node.audio ? s.node.audio.muted : false } }),
        streamDebug: (Pipewire.nodes ? Pipewire.nodes.values : []).filter(function(n) { return n.isStream }).map(function(n) { return { id: n.id, cls: String((n.properties || {})["media.class"] || ""), app: String((n.properties || {})["application.name"] || "") } }) })
    }
  }

  function scrollVolume(dir) {
    Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "2%" + (dir > 0 ? "+" : "-")])
  }
  function toggleMute() {
    if (sink && sink.audio) sink.audio.muted = !sink.audio.muted
    else Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
  }
  function toggleMicMute() {
    if (source && source.audio) source.audio.muted = !source.audio.muted
    else Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
  }
  function volGlyph() {
    var v = muted ? 0 : vol
    return muted || vol < 0 ? "󰝟" : (v < 0.34 ? "󰕿" : (v < 0.67 ? "󰖀" : "󰕾"))
  }
  function launch(cmd) {
    hovered = false
    Quickshell.execDetached(["sh", "-c", "sleep 0.4; exec \"$@\"", "sh"].concat(cmd))
  }

  // ---- Launcher: one field for applications, files/folders and the web.
  //      Omarchy's menu tree and apps are live sources; files come from
  //      search.sh on a short debounce; the last row searches the web.
  readonly property var launcherResults: {
    var query = root.launcherQuery.trim()
    if (root.launcherMenuView) return root.embeddedMenuResults(query)
    var out = []
    // "w " narrows the search to open windows; ordinary queries also offer
    // matching windows after the app rows. The prefix is read before trimming,
    // since its trailing space is what marks it.
    var rawProbe = String(root.launcherQuery || "").replace(/^\s+/, "")
    var windowOnly = rawProbe.toLowerCase().indexOf("w ") === 0
    if (windowOnly) {
      var windowQuery = rawProbe.slice(2).trim()
      var windowMatches = LauncherModel.rankWindows(root.launcherWindowItems, windowQuery, 12)
      for (var w = 0; w < windowMatches.length; w++) {
        var match = windowMatches[w]
        out.push({
          key: match.key, kind: "window", title: match.title,
          subtitle: match.label + (match.minimized ? " · minimized" : ""),
          icon: match.icon, glyph: "󰖲", window: match
        })
      }
      return out
    }
    var apps = DesktopEntries.applications ? DesktopEntries.applications.values : []
    var appLibrary = root.shell ? root.shell.appLibrary : null
    var matches = LauncherModel.rankApps(apps, query, query === "" ? 10 : 6,
      appLibrary && typeof appLibrary.isHiddenEntry === "function"
        ? function(entry) { return appLibrary.isHiddenEntry(entry) } : null)
    for (var i = 0; i < matches.length; i++) {
      var entry = matches[i]
      out.push({
        key: "app:" + String(entry.id || ""),
        kind: "app",
        title: String(entry.name || entry.id || ""),
        subtitle: String(entry.genericName || entry.comment || strings.t("launcher.application")),
        icon: String(entry.icon || ""),
        entry: entry
      })
    }
    if (query === "") {
      out.push({
        key: "menu-root",
        kind: "menu-root",
        title: strings.t("launcher.omarchyMenu"),
        subtitle: strings.t("launcher.omarchyMenuHint"),
        glyph: "󰍜",
        menuId: "root"
      })
      return out
    }

    if (LauncherModel.queryHasWord(query, "menu") || query.trim().toLowerCase() === "omarchy") {
      out.unshift({
        key: "menu-root",
        kind: "menu-root",
        title: strings.t("launcher.omarchyMenu"),
        subtitle: strings.t("launcher.omarchyMenuHint"),
        glyph: "󰍜",
        menuId: "root"
      })
    }

    if (query.length >= 2 && !LauncherModel.isUrl(query)) {
      var openWindows = LauncherModel.rankWindows(root.launcherWindowItems, query, 4)
      for (var ow = 0; ow < openWindows.length; ow++) {
        var openWin = openWindows[ow]
        out.push({
          key: openWin.key, kind: "window", title: openWin.title,
          subtitle: openWin.label + (openWin.minimized ? " · minimized" : ""),
          icon: openWin.icon, glyph: "󰖲", window: openWin
        })
      }
    }

    var menuItems = root.rankLauncherMenuMatches(query, 8)
    for (var m = 0; m < menuItems.length; m++) {
      var menuMatch = menuItems[m]
      out.push({
        key: "menu-entry:" + String(menuMatch.row.itemId),
        kind: "menu-entry",
        title: menuMatch.row.path,
        subtitle: menuMatch.row.detail || menuMatch.entry.description || strings.t("launcher.omarchyMenuHint"),
        glyph: menuMatch.row.icon || menuMatch.entry.icon
          || (menuMatch.entry.kind === "action" ? "󰐊" : "󰍜"),
        iconFont: menuMatch.row.iconFont || menuMatch.entry.iconFont || "",
        appIcon: menuMatch.row.appIcon || "",
        menuId: menuMatch.entry.id,
        menuRow: menuMatch.row
      })
    }

    var commands = LauncherModel.rankCommands(root.launcherCommands, query, 6)
    for (var c = 0; c < commands.length; c++) {
      var command = commands[c]
      out.push({
        key: "command:" + String(command.route),
        kind: "command",
        title: String(command.route),
        subtitle: String(command.summary || "") + (command.args ? " · " + command.args : ""),
        glyph: "󰆍",
        command: command
      })
    }

    if (LauncherModel.isUrl(query)) {
      var address = LauncherModel.normalizeUrl(query)
      out.unshift({
        key: "url:" + address,
        kind: "url",
        title: address,
        subtitle: strings.t("launcher.openAddress"),
        glyph: "󰖟",
        url: address
      })
    }

    var files = root.launcherFileResults || []
    for (var j = 0; j < files.length && j < 8; j++) {
      var file = files[j]
      out.push({
        key: (file.isDir ? "folder:" : "file:") + file.path,
        kind: file.isDir ? "folder" : "file",
        title: file.title,
        subtitle: file.subtitle,
        glyph: file.isDir ? "󰉋" : "󰈔",
        path: file.path
      })
    }

    if (query.indexOf("/") < 0 && query.indexOf("~") !== 0) {
      out.push({
        key: "web:search",
        kind: "web",
        title: strings.t("launcher.webSearch").arg(query),
        subtitle: strings.t("launcher.webHint"),
        glyph: "󰖟",
        url: LauncherModel.searchUrl(query)
      })
    }
    return out
  }

  function rankLauncherMenuMatches(query, limit) {
    var out = []
    if (!root.launcherMenuGuardsReady || !root.launcherMenuItemsById) return out
    var needle = String(query || "").trim()
    if (!needle) return out
    var active = root.launcherMenuView ? root.launcherMenuActive : "root"
    for (var i = 0; i < root.launcherMenuItemOrder.length; i++) {
      var entry = root.launcherMenuItemsById[root.launcherMenuItemOrder[i]]
      if (!entry || entry.id === "root"
          || !OmarchyMenuModel.isDescendantOf(root.launcherMenuItemsById, entry.id, active)) continue
      var visible = OmarchyMenuModel.isVisible(root.launcherMenuItemsById,
        root.launcherMenuItemOrder, root.launcherMenuWhen, entry)
      if (!visible || OmarchyMenuModel.isDisabled(root.launcherMenuDisabled, entry)
          || !OmarchyMenuModel.matchesQuery(entry, needle, true)) continue
      var detail = OmarchyMenuModel.parentPathFor(root.launcherMenuItemsById, entry.id)
      var row = OmarchyMenuModel.displayRow(root.launcherMenuItemsById,
        root.launcherMenuItemOrder, root.launcherMenuChecked,
        root.launcherMenuDisabled, entry, detail,
        OmarchyMenuModel.searchScore(root.launcherMenuItemsById, entry, needle), "")
      out.push({ entry: entry, row: row })
    }
    out.sort(function(a, b) {
      if (a.row.score !== b.row.score) return a.row.score - b.row.score
      return String(a.row.path).localeCompare(String(b.row.path))
    })
    return out.slice(0, Math.max(0, Number(limit) || 0))
  }

  function embeddedMenuResults(query) {
    if (root.launcherMenuMode === "keybindings") {
      if (!root.launcherKeybindingsLoaded) return [{
        key: "menu:keybindings-loading", kind: "menu-info",
        title: strings.t("launcher.keybindingsLoading"), subtitle: "", glyph: "󰔟"
      }]
      var keybindings = []
      var keyQuery = String(query || "").trim().toLowerCase()
      for (var k = 0; k < root.launcherKeybindings.length; k++) {
        var binding = root.launcherKeybindings[k]
        if (keyQuery && String(binding.label || "").toLowerCase().indexOf(keyQuery) < 0) continue
        keybindings.push({
          key: "keybinding:" + k, kind: "menu-keybinding",
          title: binding.label, subtitle: strings.t("launcher.keybindingRun"),
          glyph: "󰌌", keybinding: binding
        })
      }
      return keybindings
    }
    if (!root.launcherMenuGuardsReady) {
      return [{
        key: "menu:loading",
        kind: "menu-info",
        title: strings.t("launcher.omarchyMenuLoading"),
        subtitle: "",
        glyph: "󰔟"
      }]
    }
    var out = []
    var active = root.launcherMenuItemsById[root.launcherMenuActive]
      ? root.launcherMenuActive : "root"
    if (query) {
      var matches = root.rankLauncherMenuMatches(query, 80)
      for (var m = 0; m < matches.length; m++) {
        var found = matches[m]
        out.push({
          key: "menu-row:" + found.entry.id,
          kind: "menu-row",
          title: found.row.label,
          subtitle: found.row.detail || found.entry.description || found.row.path,
          glyph: found.row.icon || (found.entry.kind === "menu" ? "󰍜" : "󰐊"),
          iconFont: found.row.iconFont || "",
          appIcon: found.row.appIcon || "",
          childCount: found.row.childCount,
          menuId: found.entry.id,
          menuEntry: found.entry,
          disabled: found.row.disabled
        })
      }
      return out
    }

    var altIds = OmarchyMenuModel.altVariantIds(root.launcherMenuItemsById, root.launcherMenuItemOrder)
    for (var i = 0; i < root.launcherMenuItemOrder.length; i++) {
      var entry = root.launcherMenuItemsById[root.launcherMenuItemOrder[i]]
      if (!entry || entry.parent !== active || altIds[entry.id]) continue
      if (!OmarchyMenuModel.isVisible(root.launcherMenuItemsById,
          root.launcherMenuItemOrder, root.launcherMenuWhen, entry)) continue
      var displayed = root.launcherMenuAltHeld
        ? OmarchyMenuModel.altVariant(root.launcherMenuItemsById,
          root.launcherMenuWhen, root.launcherMenuDisabled, entry) || entry
        : entry
      var row = OmarchyMenuModel.displayRow(root.launcherMenuItemsById,
        root.launcherMenuItemOrder, root.launcherMenuChecked,
        root.launcherMenuDisabled, displayed, displayed.description, displayed.order, "")
      out.push({
        key: "menu-row:" + displayed.id,
        kind: displayed.kind === "app" ? "menu-app" : "menu-row",
        title: row.label,
        subtitle: query || displayed.snapshotTitle ? row.detail : "",
        glyph: row.icon || (row.childCount > 0 ? "󰍜" : "󰐊"),
        iconFont: row.iconFont || "",
        appIcon: row.appIcon || "",
        childCount: row.childCount,
        menuId: displayed.id,
        menuEntry: displayed,
        disabled: row.disabled
      })
    }
    return out
  }

  function launcherMenuTitle() {
    if (root.launcherMenuMode === "keybindings")
      return strings.t("launcher.keybindingsTitle")
    var entry = root.launcherMenuItemsById[root.launcherMenuActive]
    return entry ? (entry.title || entry.label || "Go") : "Go"
  }

  function launcherMenuCanGoBack() {
    return root.launcherMenuView && root.launcherMenuMode !== "keybindings"
      && root.launcherMenuActive !== "root"
  }

  function enterLauncherMenu(id, pushHistory) {
    var target = root.launcherMenuItemsById[id]
    if (!target && id !== "root") id = "root"
    target = root.launcherMenuItemsById[id]
    if (target && target.kind === "link") id = target.target || "root"
    if (pushHistory && id !== root.launcherMenuActive)
      root.launcherMenuStack = root.launcherMenuStack.concat([root.launcherMenuActive])
    root.launcherMenuView = true
    root.launcherMenuActive = id || "root"
    root.launcherQuery = ""
    if (launcherInput) launcherInput.text = ""
    root.launcherIndex = 0
    var providerEntry = root.launcherMenuItemsById[root.launcherMenuActive]
    if (providerEntry && providerEntry.provider && providerEntry.provider !== "apps") {
      var loaded = ({})
      for (var key in root.launcherMenuProvidersLoaded) loaded[key] = root.launcherMenuProvidersLoaded[key]
      delete loaded[root.launcherMenuActive]
      root.launcherMenuProvidersLoaded = loaded
    }
    root.loadLauncherMenuProvider(root.launcherMenuActive)
    Qt.callLater(function() { if (root.launcherOpen && launcherInput) launcherInput.forceActiveFocus() })
  }

  function enterLauncherKeybindings() {
    root.launcherMenuView = true
    root.launcherMenuMode = "keybindings"
    root.launcherMenuActive = "root"
    root.launcherMenuStack = []
    root.launcherQuery = ""
    if (launcherInput) launcherInput.text = ""
    root.launcherIndex = 0
    if (!root.launcherKeybindingsLoaded && !launcherKeybindingsProc.running)
      launcherKeybindingsProc.running = true
    Qt.callLater(function() { if (root.launcherOpen && launcherInput) launcherInput.forceActiveFocus() })
  }

  function backLauncherMenu() {
    if (root.launcherMenuStack.length > 0) {
      var previous = root.launcherMenuStack[root.launcherMenuStack.length - 1]
      root.launcherMenuStack = root.launcherMenuStack.slice(0, -1)
      root.enterLauncherMenu(previous, false)
      return true
    }
    var current = root.launcherMenuItemsById[root.launcherMenuActive]
    if (current && current.parent && current.parent !== "root") {
      root.enterLauncherMenu(current.parent, false)
      return true
    }
    return false
  }

  function launcherMenuProviderSpec(name) {
    if (name === "fonts") return {
      script: "current=$(omarchy-font-current 2>/dev/null); omarchy-font-list 2>/dev/null | while read -r f; do [[ -z $f ]] && continue; printf '%s\\t%s\\t%s\\n' \"$f\" \"$f\" \"$current\"; done"
    }
    if (name === "power-profiles") return {
      script: "current=$(powerprofilesctl get 2>/dev/null); omarchy-powerprofiles-list 2>/dev/null | while read -r p; do [[ -z $p ]] && continue; printf '%s\\t%s\\t%s\\n' \"$p\" \"$p\" \"$current\"; done"
    }
    if (name === "kernels") return {
      script: "current=$(omarchy-kernel get 2>/dev/null); omarchy-kernel list 2>/dev/null | while read -r k; do [[ -z $k ]] && continue; printf '%s\\t%s\\t%s\\n' \"$k\" \"$k\" \"$current\"; done"
    }
    if (name === "snapshots") return {
      script: "[[ $(omarchy-boot-backend) == systemd-boot ]] || exit 0; omarchy-snapshot list 2>/dev/null | while IFS=$'\\t' read -r n title; do [[ -z $n ]] && continue; printf '%s\\t%s\\t\\n' \"$title\" \"$n\"; done"
    }
    if (name === "languages") return {
      script: "current=$(omarchy-language 2>/dev/null); omarchy-language list 2>/dev/null | while IFS=$'\\t' read -r name code english; do [[ -z $code ]] && continue; printf '%s\\t%s\\t%s\\t%s\\n' \"$name\" \"$code\" \"$current\" \"$english\"; done"
    }
    return null
  }

  function launcherMenuShellQuote(value) {
    return "'" + String(value || "").replace(/'/g, "'\\''") + "'"
  }

  function launcherProviderAction(provider, value) {
    var quoted = root.launcherMenuShellQuote(value)
    if (provider === "fonts") return "omarchy-font-set " + quoted
    if (provider === "power-profiles") return "omarchy-powerprofiles-set autodetect " + quoted
    if (provider === "kernels") return "omarchy-kernel set " + quoted
    if (provider === "snapshots") return "omarchy-launch-floating-terminal-with-presentation omarchy-snapshot boot " + quoted
    if (provider === "languages") return "omarchy-language " + quoted
    return ""
  }

  function launcherProviderIcon(provider) {
    if (provider === "fonts") return ""
    if (provider === "power-profiles") return "󰾆"
    if (provider === "kernels") return ""
    if (provider === "snapshots") return "󰁯"
    if (provider === "languages") return "󰗊"
    return ""
  }

  function launcherProviderLabel(provider, value) {
    if (provider === "power-profiles") {
      if (value === "power-saver") return strings.t("battery.profilePowerSaver")
      if (value === "balanced") return strings.t("battery.profileBalanced")
      if (value === "performance") return strings.t("battery.profilePerformance")
    }
    return value
  }

  function loadLauncherMenuProvider(id) {
    var entry = root.launcherMenuItemsById[id]
    if (!entry || !entry.provider) return
    if (entry.provider === "apps") {
      var appLibrary = root.shell ? root.shell.appLibrary : null
      if (!appLibrary || typeof appLibrary.sortedEntries !== "function") return
      var appRows = []
      var sorted = appLibrary.sortedEntries("")
      for (var i = 0; i < sorted.length; i++) {
        var desktop = sorted[i].entry
        var appId = String(desktop && desktop.id || "")
        if (!appId) continue
        var subtext = appLibrary.entrySubtext(desktop)
        var aliases = subtext ? [subtext] : []
        try {
          if (desktop.keywords && typeof desktop.keywords.join === "function")
            aliases = aliases.concat(desktop.keywords)
        } catch (e) { }
        appRows.push({
          id: "apps." + appId, parent: "apps", kind: "app",
          icon: "", iconFont: "", appIcon: String(desktop.icon || ""),
          appId: appId, label: appLibrary.entryName(desktop), title: "",
          target: "", description: subtext, action: "", provider: "",
          aliases: aliases, searchTerms: [], when: "", checked: "",
          disabled: "", order: 0
        })
      }
      var mergedApps = OmarchyMenuModel.mergeAppRows(root.launcherMenuItemsById,
        root.launcherMenuItemOrder, appRows)
      root.launcherMenuItemsById = mergedApps.items
      root.launcherMenuItemOrder = mergedApps.itemOrder
      root.markLauncherMenuProviderLoaded(id)
      return
    }
    var spec = root.launcherMenuProviderSpec(entry.provider)
    if (!spec) return
    if (launcherMenuProviderProc.running) {
      if (root.launcherMenuProviderQueue.indexOf(id) < 0)
        root.launcherMenuProviderQueue = root.launcherMenuProviderQueue.concat([id])
      return
    }
    root.markLauncherMenuProviderLoaded(id)
    launcherMenuProviderProc.menuId = id
    launcherMenuProviderProc.provider = entry.provider
    launcherMenuProviderProc.command = ["bash", "-lc", spec.script]
    launcherMenuProviderProc.collected = ""
    launcherMenuProviderProc.running = true
  }

  function markLauncherMenuProviderLoaded(id) {
    var next = ({})
    for (var key in root.launcherMenuProvidersLoaded) next[key] = root.launcherMenuProvidersLoaded[key]
    next[id] = true
    root.launcherMenuProvidersLoaded = next
  }

  function mergeLauncherMenuProviderRows(raw, id, provider) {
    var lines = String(raw || "").split("\n")
    var rows = []
    var used = ({})
    for (var i = 0; i < lines.length; i++) {
      var parts = lines[i].trim().split("\t")
      var rawLabel = parts[0] || ""
      if (!rawLabel) continue
      var value = parts[1] || rawLabel
      var current = parts[2] || ""
      var labelParts = provider === "snapshots"
        ? OmarchyMenuModel.snapshotTitleParts(rawLabel) : [rawLabel, ""]
      var label = root.launcherProviderLabel(provider, labelParts[0])
      if (!label) continue
      var rowId = id + "." + OmarchyMenuModel.slugify(value)
      while (used[rowId] || root.launcherMenuItemsById[rowId]) rowId += "-"
      used[rowId] = true
      rows.push({
        id: rowId, parent: id, kind: "action",
        icon: value === current ? "✓" : root.launcherProviderIcon(provider),
        iconFont: "", label: label, title: "", target: "",
        description: labelParts[1], snapshotTitle: provider === "snapshots" ? rawLabel : "",
        action: root.launcherProviderAction(provider, value), provider: "",
        aliases: [], searchTerms: (parts[3] ? [parts[3]] : [])
          .concat(label !== rawLabel ? [rawLabel] : []),
        when: "", checked: "", disabled: "", order: root.launcherMenuItemOrder.length
      })
    }
    var merged = OmarchyMenuModel.swapProviderRows(root.launcherMenuItemsById,
      root.launcherMenuItemOrder, id, rows)
    root.launcherMenuItemsById = merged.items
    root.launcherMenuItemOrder = merged.itemOrder
    root.evaluateLauncherMenuGuards()
  }

  function loadLauncherMenuProvidersForSearch(query) {
    if (!String(query || "").trim() || !root.launcherMenuGuardsReady) return
    for (var i = 0; i < root.launcherMenuItemOrder.length; i++) {
      var entry = root.launcherMenuItemsById[root.launcherMenuItemOrder[i]]
      if (!entry || !entry.provider || root.launcherMenuProvidersLoaded[entry.id]) continue
      if (OmarchyMenuModel.isVisible(root.launcherMenuItemsById,
          root.launcherMenuItemOrder, root.launcherMenuWhen, entry))
        root.loadLauncherMenuProvider(entry.id)
    }
  }

  function activateLauncherMenuEntry(entry) {
    if (!entry || !root.launcherMenuGuardsReady) return
    if (entry.when && root.launcherMenuWhen[entry.id] === false) return
    if (OmarchyMenuModel.isDisabled(root.launcherMenuDisabled, entry)) return
    if (entry.kind === "menu" || entry.kind === "link") {
      root.enterLauncherMenu(entry.target || entry.id, true)
      return
    }
    if (entry.kind === "app") {
      var appLibrary = root.shell ? root.shell.appLibrary : null
      root.closeLauncher()
      if (appLibrary && typeof appLibrary.launch === "function")
        appLibrary.launch(entry.appId, entry.label)
      return
    }
    root.runLauncherMenuAction(entry.id, entry.action)
  }

  function runLauncherMenuAction(id, action) {
    var command = String(action || "")
    if (!command) return
    root.closeLauncher()
    var summon = OmarchyMenuModel.summonAction(command)
    if (summon) {
      if (summon.id === "omarchy.menu") {
        var payload = ({})
        try { payload = JSON.parse(summon.payload || "{}") } catch (e) { payload = ({}) }
        root.openLauncher("")
        if (payload.mode === "keybindings") root.enterLauncherKeybindings()
        else root.enterLauncherMenu(payload.initialMenu || payload.menu || "root", false)
        return
      }
      if (root.shell && root.shell.summon(summon.id, summon.payload)) return
    }
    Quickshell.execDetached(["bash", "-lc", command])
  }

  function evaluateLauncherMenuGuards() {
    if (!root.launcherMenuLoaded) return
    if (launcherMenuGuardProc.running) {
      root.launcherMenuGuardsPending = true
      return
    }
    root.launcherMenuGuardsPending = false
    var script = OmarchyMenuModel.guardScript(root.launcherMenuItemsById)
    if (!script) {
      root.launcherMenuWhen = ({})
      root.launcherMenuChecked = ({})
      root.launcherMenuDisabled = ({})
      root.launcherMenuGuardsReady = true
      return
    }
    root.launcherMenuGuardsReady = false
    launcherMenuGuardProc.collected = ""
    launcherMenuGuardProc.command = ["bash", "-lc", script]
    launcherMenuGuardProc.running = true
  }

  function openLauncher(query) {
    var q = typeof query === "string" ? query : ""
    if (root.settingsMenuOpen) root.closeSettingsMenu()
    if (root.trayMenuOpen) root.closeTrayMenu()
    root.endTakeover()
    root.peek = false
    peekTimer.stop()
    leaveTimer.stop()
    root.tipItem = null
    root.tipText = ""
    tipTimer.stop()
    root.launcherOpen = true
    root.launcherQuery = q
    // Keep the regular app/file launcher as the default; Omarchy's full
    // menu opens from its dedicated result inside this same surface.
    root.launcherMenuView = false
    root.launcherMenuMode = "menu"
    root.launcherMenuActive = "root"
    root.launcherMenuStack = []
    if (launcherInput) launcherInput.text = q
    root.launcherIndex = 0
    root.launcherFileResults = []
    root.launcherSearching = false
    if (!root.launcherMenuLanguageLoaded && !launcherMenuLanguageProc.running)
      launcherMenuLanguageProc.running = true
    if (root.launcherMenuLoaded) root.evaluateLauncherMenuGuards()
    root.stopLauncherFileSearch()
    launcherFileDebounce.stop()
    if (!root.launcherMenuView && q.trim().length >= 2) launcherFileDebounce.restart()
    Qt.callLater(function() {
      if (!root.launcherOpen || !launcherInput) return
      if (launcherInput.text !== root.launcherQuery) launcherInput.text = root.launcherQuery
      launcherInput.forceActiveFocus()
      launcherInput.cursorPosition = launcherInput.length
    })
  }

  function closeLauncher() {
    if (!root.launcherOpen) return
    root.launcherOpen = false
    root.launcherQuery = ""
    root.launcherMenuView = false
    root.launcherMenuMode = "menu"
    root.launcherMenuActive = "root"
    root.launcherMenuStack = []
    root.launcherMenuAltHeld = false
    if (launcherInput) launcherInput.text = ""
    root.launcherIndex = 0
    root.launcherFileResults = []
    root.launcherSearching = false
    launcherFileDebounce.stop()
    root.stopLauncherFileSearch()
  }

  function toggleLauncher() {
    if (root.launcherOpen) root.closeLauncher()
    else root.openLauncher("")
  }

  function setLauncherQuery(value) {
    var q = String(value || "")
    if (root.launcherQuery === q) return
    root.launcherQuery = q
    // TextInput owns its text while the user types, so mirror programmatic
    // changes (the clear button) back into it explicitly.
    if (launcherInput && launcherInput.text !== q) launcherInput.text = q
    root.launcherIndex = 0
    root.launcherFileResults = []
    root.launcherSearching = false
    root.stopLauncherFileSearch()
    launcherFileDebounce.stop()
    if (root.launcherOpen && !root.launcherMenuView && q.trim().length >= 2)
      launcherFileDebounce.restart()
    if (root.launcherOpen && root.launcherMenuGuardsReady)
      root.loadLauncherMenuProvidersForSearch(q)
  }

  function moveLauncher(delta) {
    var count = root.launcherResults.length
    if (count === 0) return
    var step = delta < 0 ? -1 : 1
    var remaining = Math.abs(delta)
    var next = root.launcherIndex
    while (remaining > 0) {
      var attempts = 0
      do {
        next = (next + step + count) % count
        attempts++
      } while (attempts < count && root.launcherResults[next].disabled)
      if (!root.launcherResults[next].disabled) remaining--
      else break
    }
    root.launcherIndex = next
    if (launcherList) launcherList.positionViewAtIndex(next, ListView.Contain)
  }

  function activateLauncher() {
    if (root.launcherIndex < 0 || root.launcherIndex >= root.launcherResults.length) return
    root.activateLauncherResult(root.launcherResults[root.launcherIndex])
  }

  function activateLauncherResult(result) {
    if (!result) return
    if (result.kind === "app") {
      root.closeLauncher()
      root.launchDesktopEntry(result.entry)
      return
    }
    if (result.kind === "window") {
      // The launcher holds exclusive keyboard focus; focus the window once
      // the layer surface has let go, or the compositor restores the old one.
      root.pendingWindowFocus = result.window
      root.closeLauncher()
      windowFocusTimer.restart()
      return
    }
    if (result.kind === "file" || result.kind === "folder") {
      var path = String(result.path || "")
      root.closeLauncher()
      if (path !== "") Quickshell.execDetached(["xdg-open", path])
      return
    }
    if (result.kind === "command") {
      var argv = LauncherModel.commandArgv(result.command)
      root.closeLauncher()
      if (argv.length > 0) Quickshell.execDetached(argv)
      return
    }
    if (result.kind === "menu-root") {
      root.enterLauncherMenu("root", false)
      return
    }
    if (result.kind === "menu-keybinding") {
      var binding = result.keybinding
      root.closeLauncher()
      if (binding && binding.dispatcher)
        Quickshell.execDetached(["omarchy-menu-keybindings", "--dispatch",
          binding.dispatcher, binding.arg])
      return
    }
    if (result.kind === "menu-entry" || result.kind === "menu-row" || result.kind === "menu-app") {
      root.activateLauncherMenuEntry(result.menuEntry || root.launcherMenuItemsById[result.menuId])
      return
    }
    if (result.kind === "menu-back") {
      root.backLauncherMenu()
      return
    }
    if (result.kind === "menu-info") return
    var url = String(result.url || "")
    root.closeLauncher()
    if (url !== "") Quickshell.execDetached(["omarchy", "launch", "browser", url])
  }

  function launchDesktopEntry(entry) {
    if (!entry) return
    var id = String(entry.id || "")
    if (id === "") return
    var appLibrary = root.shell ? root.shell.appLibrary : null
    if (appLibrary && typeof appLibrary.launch === "function") {
      appLibrary.launch(id, String(entry.name || id))
      return
    }
    var command = []
    try {
      command = (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
    } catch (e) { command = [] }
    if (entry.runInTerminal && command.length > 0) {
      Quickshell.execDetached(["omarchy-launch-tui"].concat(command))
      return
    }
    // The model's id omits the .desktop suffix; gtk-launch needs it back.
    Quickshell.execDetached(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
  }

  // A killed search still delivers its (empty) output, so every search owns a
  // fresh Process carrying the serial it was started for. Late output from an
  // older search then fails the serial check instead of clearing newer hits.
  function stopLauncherFileSearch() {
    root.launcherSearchSerial++
    if (launcherSearchProc) {
      launcherSearchProc.destroy()
      launcherSearchProc = null
    }
  }

  function startLauncherFileSearch() {
    if (!root.launcherOpen) return
    var query = root.launcherQuery.trim()
    root.stopLauncherFileSearch()
    if (query.length < 2) {
      root.launcherFileResults = []
      root.launcherSearching = false
      return
    }
    var serial = root.launcherSearchSerial
    var proc = launcherSearchComponent.createObject(root, {
      serial: serial,
      command: [root.searchScript, query]
    })
    if (!proc) {
      root.launcherSearching = false
      return
    }
    launcherSearchProc = proc
    proc.running = true
    root.launcherSearching = true
  }

  function acceptLauncherFiles(raw, serial) {
    if (serial !== root.launcherSearchSerial || !root.launcherOpen) return
    root.launcherFileResults = LauncherModel.parseFileRows(raw, root.homeDir)
    root.launcherSearching = false
    if (root.launcherIndex >= root.launcherResults.length)
      root.launcherIndex = Math.max(0, root.launcherResults.length - 1)
  }

  function acceptLauncherMenu(raw, extension) {
    var previous = extension ? root.launcherMenuExtensionItems : root.launcherMenuBaseItems
    var parsed = OmarchyMenuModel.keepMenuRows(previous, raw, !extension)
    if (extension) root.launcherMenuExtensionItems = parsed
    else root.launcherMenuBaseItems = parsed
    if (extension) root.launcherMenuExtensionLoaded = true
    else root.launcherMenuBaseLoaded = true
    root.rebuildLauncherMenuModel()
  }

  function rebuildLauncherMenuModel() {
    var translated = OmarchyMenuModel.applyTranslations(
      root.launcherMenuBaseItems, root.launcherMenuCatalog)
    var rootCatalog = root.launcherMenuCatalog.root || ({})
    var merged = OmarchyMenuModel.mergeMenuSources(translated,
      root.launcherMenuExtensionItems, rootCatalog.label || "Go")
    root.launcherMenuItemsById = merged.items
    root.launcherMenuItemOrder = merged.itemOrder
    root.launcherMenuLoaded = root.launcherMenuBaseLoaded
      && root.launcherMenuExtensionLoaded && root.launcherMenuCatalogLoaded
    if (root.launcherMenuLoaded) root.evaluateLauncherMenuGuards()
  }

  function acceptLauncherMenuLanguage(raw) {
    root.launcherMenuLanguage = String(raw || "").trim() || "en"
    if (!/^[a-z]{2,3}(-[A-Za-z]{2})?$/.test(root.launcherMenuLanguage))
      root.launcherMenuLanguage = "en"
    root.launcherMenuLanguageLoaded = true
    launcherMenuCatalogProc.command = ["bash", "-lc",
      "if [ -r \"$1\" ]; then cat -- \"$1\"; fi",
      "island-menu-catalog",
      (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy")
        + "/default/i18n/" + root.launcherMenuLanguage + "/menu.json"]
    launcherMenuCatalogProc.running = true
  }

  function acceptLauncherMenuCatalog(raw) {
    try {
      root.launcherMenuCatalog = JSON.parse(String(raw || "")) || ({})
    } catch (e) {
      root.launcherMenuCatalog = ({})
    }
    root.launcherMenuCatalogLoaded = true
    root.rebuildLauncherMenuModel()
  }

  Component {
    id: launcherSearchComponent
    Process {
      id: searchProc
      property int serial: 0
      stdout: StdioCollector {
        waitForEnd: true
        onStreamFinished: root.acceptLauncherFiles(text, searchProc.serial)
      }
      onExited: function(code) {
        if (searchProc.serial === root.launcherSearchSerial)
          root.launcherSearching = false
      }
    }
  }
  Timer { id: launcherFileDebounce; interval: 220; onTriggered: root.startLauncherFileSearch() }
  Process {
    id: launcherCommandsProc
    command: ["omarchy", "commands", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = null
        try { parsed = JSON.parse(text) } catch (e) { parsed = null }
        root.launcherCommands = parsed && parsed.ok && Array.isArray(parsed.commands) ? parsed.commands : []
      }
    }
    onExited: function(code) {
      if (code !== 0) root.launcherCommands = []
    }
  }
  FileView {
    id: launcherMenuFile
    path: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy")
      + "/default/omarchy/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onLoaded: root.acceptLauncherMenu(text(), false)
    onLoadFailed: {
      if (!root.launcherMenuBaseLoaded) root.acceptLauncherMenu("", false)
    }
  }
  FileView {
    id: launcherMenuExtensionFile
    path: root.homeDir + "/.config/omarchy/extensions/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onLoaded: root.acceptLauncherMenu(text(), true)
    onLoadFailed: {
      if (!root.launcherMenuExtensionLoaded) root.acceptLauncherMenu("", true)
    }
  }
  Process {
    id: launcherMenuLanguageProc
    readonly property string languagePath: Quickshell.env("OMARCHY_LANGUAGE_FILE")
      || ((Quickshell.env("XDG_CONFIG_HOME") || (root.homeDir + "/.config")) + "/omarchy/language")
    command: ["bash", "-lc", "if [ -r \"$1\" ]; then cat -- \"$1\"; fi",
      "island-menu-language", languagePath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.acceptLauncherMenuLanguage(text)
    }
  }
  Process {
    id: launcherMenuCatalogProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.acceptLauncherMenuCatalog(text)
    }
  }
  Process {
    id: launcherKeybindingsProc
    command: ["omarchy-menu-keybindings", "--records"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = OmarchyMenuModel.parseKeybindingsRecords(text)
        root.launcherKeybindings = parsed.entries
        root.launcherKeybindingsLoaded = true
      }
    }
    onExited: function(code) {
      if (code !== 0) root.launcherKeybindingsLoaded = true
    }
  }
  Process {
    id: launcherMenuGuardProc
    property string collected: ""
    stdout: SplitParser {
      onRead: function(data) { launcherMenuGuardProc.collected += data + "\n" }
    }
    onExited: function(exitCode, exitStatus) {
      if (exitCode !== 0 || exitStatus !== 0) {
        if (root.launcherMenuGuardsPending) Qt.callLater(function() { root.evaluateLauncherMenuGuards() })
        else root.launcherMenuGuardsReady = true
        return
      }
      var nextWhen = ({})
      var nextChecked = ({})
      var nextDisabled = ({})
      var lines = launcherMenuGuardProc.collected.split("\n")
      for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim()
        if (!line) continue
        var colon = line.lastIndexOf(":")
        if (colon < 0) continue
        var value = line.substring(colon + 1) === "1"
        var rest = line.substring(0, colon)
        var tagAt = rest.lastIndexOf(":")
        if (tagAt < 0) continue
        var id = rest.substring(0, tagAt)
        var tag = rest.substring(tagAt + 1)
        if (tag === "w") nextWhen[id] = value
        else if (tag === "c") nextChecked[id] = value
        else if (tag === "d") nextDisabled[id] = value
      }
      root.launcherMenuWhen = nextWhen
      root.launcherMenuChecked = nextChecked
      root.launcherMenuDisabled = nextDisabled
      root.launcherMenuGuardsReady = true
      if (root.launcherQuery.trim()) root.loadLauncherMenuProvidersForSearch(root.launcherQuery)
      if (root.launcherMenuGuardsPending) Qt.callLater(function() { root.evaluateLauncherMenuGuards() })
    }
  }
  Process {
    id: launcherMenuProviderProc
    property string collected: ""
    property string menuId: ""
    property string provider: ""
    stdout: SplitParser {
      onRead: function(data) { launcherMenuProviderProc.collected += data + "\n" }
    }
    onExited: {
      root.mergeLauncherMenuProviderRows(launcherMenuProviderProc.collected,
        launcherMenuProviderProc.menuId, launcherMenuProviderProc.provider)
      if (root.launcherMenuProviderQueue.length > 0) {
        var queue = root.launcherMenuProviderQueue.slice()
        var nextId = queue.shift()
        root.launcherMenuProviderQueue = queue
        Qt.callLater(function() { root.loadLauncherMenuProvider(nextId) })
      }
    }
  }
  Connections {
    target: root.shell ? root.shell.appLibrary : null
    function onAppsChanged() {
      if (root.launcherMenuProvidersLoaded.apps)
        root.loadLauncherMenuProvider("apps")
    }
  }

  // ---- Panel controls: chevrons that open the bar's own panels. A chevron is
  //      offered only when its widget is actually on the bar.
  property var barWidgetIds: ({})
  function sameWidget(left, right) {
    if (left === right) return true
    var short = String(right).split(".").pop()
    return left.indexOf("." + short) === left.length - short.length - 1
  }
  function hasBarEntry(id) {
    for (var key in barWidgetIds) if (sameWidget(key, id)) return true
    return false
  }
  readonly property var panelCatalog: [
    { id: "omarchy.network", glyph: "󰤨", label: "Wi-Fi" },
    { id: "omarchy.bluetooth", glyph: "󰂯", label: "Bluetooth" },
    { id: "omarchy.audio", glyph: "󰕾", label: "Volume" },
    { id: "omarchy.agents", glyph: "󱚣", label: "AI usage" },
    { id: "omarchy.power", glyph: "󰁹", label: "Power" },
    { id: "omarchy.monitor", glyph: "󰃠", label: "Display" }
  ]
  readonly property var panelControls: panelCatalog.filter(function(c) { return hasBarEntry(c.id) })
  readonly property var footerPanels: panelCatalog.filter(function(c) {
    return c.id !== "omarchy.network" && c.id !== "omarchy.bluetooth"
      && c.id !== "omarchy.audio" && c.id !== "omarchy.monitor"
      && c.id !== "omarchy.agents" && hasBarEntry(c.id)
  })

  // ---- Extra bar widgets: anything else living on the bar gets a chip here,
  //      including third-party plugins. Stock widgets the Island already
  //      covers (clock, workspaces, tray, sliders and the six panels above)
  //      stay out so the row does not repeat them.
  property var barWidgets: []
  readonly property var nativeBarWidgets: [
    "omarchy.clock", "omarchy.workspaces", "omarchy.menu", "omarchy.tray",
    "omarchy.indicators", "omarchy.spacer", "omarchy.active-window",
    "omarchy.microphone", "omarchy.network", "omarchy.bluetooth",
    "omarchy.audio", "omarchy.agents", "omarchy.power", "omarchy.monitor",
    "omarchy.weather", "omarchy.elsewhen", "crmne.lyrics"
  ]
  readonly property var barWidgetGlyphs: ({
    "omarchy.weather": "󰖐",
    "omarchy.elsewhen": "󰥔",
    "omarchy.mv7plus": "󰍬",
    "omarchy.system-update": "󰚰",
    "omarchy.keyboard-layout": "󰌌",
    "omarchy.tailscale": "󰖂",
    "omarchy.camera": "󰄀",
    "im0001gt.screens": "󰕴",
    "dizziee.system-updates": "󰏗",
    "meviusisback.hw-monitor": "󰍛",
    "io.github.majkelll.omarchy-docker": "󰡨",
    "io.github.randazraik.xray": "󰮄",
    "io.github.juancasanueva.plugin-manager": "󰐱",
    "jankeesvw.notification-center": "󰂚",
    "tenzin.live-wallpaper": "󰸉",
    "kushal.pomodoro": "󰔛",
    "devinblack001.sysinfo": "󰍛",
    "crmne.lyrics": "\u{F0370}",
    "lutfi.glass": "󰾆",
    "kushal.nightlight-schedule": "󰔎"
  })
  function isNativeBarWidget(id) {
    for (var i = 0; i < nativeBarWidgets.length; i++)
      if (sameWidget(String(id), nativeBarWidgets[i])) return true
    return false
  }
  function barWidgetGlyph(id, name) {
    for (var key in barWidgetGlyphs)
      if (sameWidget(String(id), key)) return barWidgetGlyphs[key]
    var stem = String(name || id).replace(/^omarchy\./, "")
    var match = stem.match(/[A-Za-z0-9]/)
    return match ? match[0].toUpperCase() : "󰐱"
  }
  function hasAccessibleBarWidget(id) {
    if (hasBarEntry(id)) return true
    for (var i = 0; i < barWidgets.length; i++)
      if (barWidgets[i].id === id) return true
    return false
  }
  Process {
    id: barWidgetsProc
    command: [root.barWidgetScript, "list"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyBarWidgets(text)
    }
  }
  property int barWidgetTries: 0
  // The shell may still be coming up at login, so probe a few times; later
  // refreshes come from shell.json changes.
  Timer {
    interval: 1500
    running: root.barWidgetTries < 3
    repeat: true
    onTriggered: { root.barWidgetTries++; root.refreshBarWidgets() }
  }
  function refreshBarWidgets() {
    if (!barWidgetsProc.running) barWidgetsProc.running = true
  }
  function applyBarWidgets(raw) {
    var list = null
    try { list = JSON.parse(raw) } catch (e) { list = null }
    if (!Array.isArray(list) || list.length === 0) return
    var ids = {}
    var out = []
    for (var i = 0; i < list.length; i++) {
      var w = list[i]
      if (!w || typeof w.id !== "string" || w.id === "") continue
      ids[w.id] = true
      if (w.interactive !== true) continue
      if (isNativeBarWidget(w.id)) continue
      var label = String(w.name || w.id)
      out.push({ id: w.id, label: label, category: String(w.category || ""), glyph: barWidgetGlyph(w.id, label) })
    }
    root.barWidgetIds = ids
    root.barWidgets = out
  }
  readonly property int barWidgetRowHeight: {
    if (barWidgets.length === 0) return 0
    // The Plugins caption sits beside the flow, so only the flow's own
    // rows (eleven 26px chips across what is left of the card) add height.
    var rows = Math.ceil(barWidgets.length / 11)
    return 6 + rows * 26 + (rows - 1) * 8
  }
  Timer { id: panelFold; interval: 600; onTriggered: root.hovered = false }
  onPanelOpenChanged: if (panelOpen && panelFold.running) { panelFold.stop(); hovered = false }
  // Weather, Elsewhen and Agents are drawn by the island now, so their bar
  // chips and footer buttons open the matching internal menu instead of the
  // stock panel.
  function menuForBarWidget(id) {
    if (sameWidget(String(id), "omarchy.weather")) return "weather"
    if (sameWidget(String(id), "omarchy.elsewhen")) return "clocks"
    if (sameWidget(String(id), "omarchy.agents")) return "agents"
    return ""
  }
  function openPanel(id) {
    var menu = menuForBarWidget(id)
    if (menu !== "") { toggleSettingsMenu(menu); return }
    if (!hasAccessibleBarWidget(id)) return
    panelFold.restart()
    Quickshell.execDetached([root.barWidgetScript, "open", String(id)])
  }
  // Wheel and sideways-swipe navigation. dir +1 is the card or menu on
  // the right, -1 the one on the left; both wrap around at the ends.
  function stepPage(dir) {
    if (dir === 0 || pageCount <= 0) return false
    page = (((page + dir) % pageCount) + pageCount) % pageCount
    return true
  }
  function stepSettingsMenu(dir) {
    if (dir === 0 || menuSections.length === 0) return false
    if (wifiPromptOpen || settingsContextOpen) return false
    if (!settingsMenuOpen && !(menuSwitching && !pendingLyricsPage)) return false
    var current = menuSwitching ? pendingSettingsFocus : settingsFocus
    var i = menuSections.indexOf(current)
    if (i < 0) i = dir > 0 ? -1 : 0
    var count = menuSections.length
    toggleSettingsMenu(menuSections[(((i + dir) % count) + count) % count])
    return true
  }
  function toggleSettingsMenu(section) {
    if (root.menuSections.indexOf(section) < 0) return
    if (trayMenuOpen) closeTrayMenu()
    if (menuSwitching) {
      pendingLyricsPage = false
      pendingSettingsFocus = section
      if (launcherOpen) closeLauncher()
      settingsMenuSwitchTimer.restart()
      return
    }
    if (settingsMenuOpen && settingsFocus === section && !launcherOpen) {
      settingsMenuOpen = false
      settingsContextOpen = false
      if (wifiPromptOpen) closeWifiPrompt()
      return
    }
    if (launcherOpen || settingsMenuOpen || (expanded && page === lyricsPage)) {
      pendingLyricsPage = false
      pendingSettingsFocus = section
      settingsContextOpen = false
      if (wifiPromptOpen) closeWifiPrompt()
      menuSwitching = true
      leaveTimer.stop()
      peekTimer.stop()
      if (launcherOpen) closeLauncher()
      settingsMenuOpen = false
      hovered = false
      peek = false
      forcedOpen = false
      page = 0
      settingsMenuSwitchTimer.restart()
      return
    }
    settingsFocus = section
    settingsContextOpen = false
    settingsMenuOpen = true
    endTakeover()
    peek = false
    peekTimer.stop()
    leaveTimer.stop()
  }
  function closeSettingsMenu() {
    settingsMenuSwitchTimer.stop()
    menuSwitching = false
    settingsMenuOpen = false
    settingsContextOpen = false
    if (wifiPromptOpen) closeWifiPrompt()
  }
  function openLyricsPage() {
    if (!lyricsEnabled) return "disabled"
    if (trayMenuOpen) closeTrayMenu()
    endTakeover()
    if (settingsMenuOpen || menuSwitching) {
      pendingLyricsPage = true
      settingsContextOpen = false
      if (wifiPromptOpen) closeWifiPrompt()
      settingsMenuOpen = false
      menuSwitching = true
      leaveTimer.stop()
      hovered = false
      peek = false
      forcedOpen = false
      settingsMenuSwitchTimer.restart()
    } else {
      page = lyricsPage
      forcedOpen = true
      peek = false
      peekTimer.stop()
      leaveTimer.stop()
    }
    return "ok"
  }

  // ---- New secured network: ask for the passphrase inside the island.
  function openWifiPrompt(row) {
    if (!row || row.ssid === "") return
    if (!settingsMenuOpen || settingsFocus !== "wifi") {
      settingsFocus = "wifi"
      settingsMenuOpen = true
    }
    closeSettingsContext()
    wifiPromptSsid = String(row.ssid)
    wifiPromptPassword = ""
    wifiPromptIdentity = ""
    wifiPromptEnterprise = !!row.enterprise
    wifiPromptError = ""
    wifiPromptBusy = false
    wifiPromptOpen = true
    leaveTimer.stop()
    Qt.callLater(function() {
      if (wifiPromptEnterprise && wifiIdentityInput) wifiIdentityInput.forceActiveFocus()
      else if (wifiPasswordInput) wifiPasswordInput.forceActiveFocus()
    })
  }
  function closeWifiPrompt() {
    if (!wifiPromptOpen && !wifiConnectProc.running) return
    wifiPromptOpen = false
    wifiPromptPassword = ""
    wifiPromptIdentity = ""
    wifiPromptError = ""
    wifiPromptBusy = false
    wifiVerifyProc.handled = true
    if (wifiVerifyProc.running) wifiVerifyProc.running = false
    if (wifiConnectProc.running) wifiConnectProc.running = false
    Qt.callLater(function() { if (root.settingsMenuOpen && keyCatcher) keyCatcher.forceActiveFocus() })
  }
  function wifiConnectSucceeded() {
    if (!wifiPromptOpen) return
    wifiPromptBusy = false
    wifiPromptOpen = false
    wifiPromptPassword = ""
    wifiPromptIdentity = ""
    wifiPromptError = ""
    menuTick++
    Qt.callLater(function() { if (settingsMenuOpen && keyCatcher) keyCatcher.forceActiveFocus() })
  }
  function wifiConnectFailed() {
    if (!wifiPromptOpen) return
    wifiPromptBusy = false
    wifiPromptError = strings.t("wifi.connectFailed")
    Qt.callLater(function() { if (wifiPasswordInput) wifiPasswordInput.forceActiveFocus() })
  }
  function submitWifiPrompt() {
    if (wifiPromptBusy || wifiPromptSsid === "") return
    if (wifiPromptEnterprise && wifiPromptIdentity.trim() === "") {
      wifiPromptError = strings.t("wifi.identityRequired")
      if (wifiIdentityInput) wifiIdentityInput.forceActiveFocus()
      return
    }
    if (wifiPromptPassword === "") {
      wifiPromptError = strings.t("wifi.passwordRequired")
      if (wifiPasswordInput) wifiPasswordInput.forceActiveFocus()
      return
    }
    wifiPromptError = ""
    wifiPromptBusy = true
    var cmd = ["omarchy-network-wifi", "connect"]
    if (root.wifiDevice && root.wifiDevice.name) cmd = cmd.concat(["--interface", root.wifiDevice.name])
    if (wifiPromptEnterprise) cmd = cmd.concat(["--identity", wifiPromptIdentity.trim()])
    cmd = cmd.concat(["--password-stdin", "--", wifiPromptSsid])
    wifiConnectProc.pendingPassword = wifiPromptPassword
    wifiConnectProc.command = cmd
    wifiConnectProc.running = true
  }
  function openSettingsContext(kind, row, x, y) {
    if (!row) return
    if (!settingsMenuOpen || settingsFocus !== kind) {
      settingsFocus = kind
      settingsMenuOpen = true
    }
    settingsContextKind = kind
    settingsContextRow = row
    settingsContextX = x
    settingsContextY = y
    settingsContextOpen = true
    leaveTimer.stop()
  }
  function closeSettingsContext() {
    settingsContextOpen = false
    settingsContextRow = null
  }
  function settingsContextAction(action) {
    var row = settingsContextRow
    var kind = settingsContextKind
    if (!row) return
    closeSettingsContext()
    if (action === "panel") {
      var panelId = kind === "wifi" ? "omarchy.network" : "omarchy.bluetooth"
      if (!hasBarEntry(panelId)) return
      closeSettingsMenu()
      openPanel(panelId)
      return
    }
    if (kind === "wifi") {
      if (action === "forget") forgetWifiNetwork(row)
      else pressWifiRow(row)
      return
    }
    if (action === "forget") forgetBluetoothDevice(row)
    else if (action === "trust") toggleBluetoothTrust(row)
    else if (action === "pin") toggleBluetoothPin(row)
    else pressBluetoothRow(row)
  }
  readonly property var settingsContextActions: {
    var row = settingsContextRow
    if (!row) return []
    var out = []
    if (settingsContextKind === "wifi") {
      out.push({ id: "toggle", label: row.connected ? strings.t("wifi.disconnect") : strings.t("wifi.connect") })
      if (row.known) out.push({ id: "forget", label: strings.t("wifi.forget"), danger: true })
      if (hasBarEntry("omarchy.network")) out.push({ id: "panel", label: strings.t("wifi.settings") })
    } else {
      out.push({ id: "toggle", label: row.connected ? strings.t("bluetooth.disconnect")
        : (row.known ? strings.t("bluetooth.connect") : strings.t("bluetooth.pair")) })
      out.push({ id: "pin", label: row.pinned ? strings.t("bluetooth.unpin") : strings.t("bluetooth.pin") })
      if (row.known) out.push({ id: "forget", label: strings.t("bluetooth.forget"), danger: true })
      if (row.known) out.push({ id: "trust", label: row.trusted ? strings.t("bluetooth.untrust") : strings.t("bluetooth.trust") })
      if (hasBarEntry("omarchy.bluetooth")) out.push({ id: "panel", label: strings.t("bluetooth.settings") })
    }
    return out
  }
  onSettingsMenuOpenChanged: {
    applyLyricsTakeover()
    syncWifiScanner()
    if (!settingsMenuOpen) {
      closeSettingsContext()
      if (wifiPromptOpen) closeWifiPrompt()
    }
    if (settingsMenuOpen) {
      if (settingsFocus === "notifications") { notifNavIndex = -1; markNotificationsRead() }
      if (settingsFocus === "clipboard") {
        clipNavIndex = -1
        clipQuery = ""
        if (clipSearchInput) clipSearchInput.text = ""
        Qt.callLater(function() { Qt.callLater(function() { if (clipSearchInput) clipSearchInput.forceActiveFocus() }) })
      }
      if (settingsFocus === "weather") refreshWeather(true)
      else if (settingsFocus === "agents") refreshAgents()
      else if (settingsFocus === "wifi") refreshNetworkInfo(true)
      Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
    }
  }

  // ---- System tray: the same StatusNotifierItems the bar's tray reads.
  readonly property var trayItems: {
    var values = SystemTray.items ? SystemTray.items.values : []
    var out = []
    for (var i = 0; i < values.length; i++) {
      var item = values[i]
      if (!item || item.status === Status.Passive) continue
      out.push(item)
    }
    return out
  }
  // Open windows, grouped by their desktop entry, so the Apps row shows every
  // running app and not only the handful that publish a tray icon.
  // Desktop-entry lookups run per window and per history row, and the
  // heuristic miss path scans every entry, so cache by app id until the
  // applications list itself changes.
  property var desktopEntryCache: ({ values: null, byId: ({}) })
  function desktopEntryForAppId(appId) {
    var id = String(appId || "").trim()
    if (id === "") return null
    // Mutate the holder instead of reassigning properties: this runs from
    // bindings (runningApps, row icons), and property writes mid-evaluation
    // would loop those bindings.
    var cache = root.desktopEntryCache
    var values = DesktopEntries.applications ? DesktopEntries.applications.values : []
    if (cache.values !== values) {
      cache.values = values
      cache.byId = ({})
    }
    if (id in cache.byId) return cache.byId[id]
    var found = desktopEntryLookup(id)
    cache.byId[id] = found
    return found
  }
  function desktopEntryLookup(id) {
    try {
      var found = DesktopEntries.heuristicLookup(id)
      if (found) return found
    } catch (e) { /* fall through to the id scan */ }
    var values = DesktopEntries.applications ? DesktopEntries.applications.values : []
    var lower = id.toLowerCase()
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (!entry) continue
      var cls = String(entry.startupClass || "").toLowerCase()
      var eid = String(entry.id || "").toLowerCase()
      if (cls === lower || eid === lower || eid.replace(/\.desktop$/, "") === lower) return entry
    }
    // Window classes do not always equal the desktop id (Orca's is orca-ide
    // while its entry is stably-orca). Fall back to a distinctive name token.
    var tokens = lower.split(/[^a-z0-9]+/).filter(function(t) {
      return t.length >= 4 && t !== "desktop" && t !== "org" && t !== "com"
    })
    for (var j = 0; j < values.length; j++) {
      var candidate = values[j]
      if (!candidate) continue
      if (IslandMenus.mediaAppMatches(id,
          String(candidate.id || "") + " " + String(candidate.startupClass || ""),
          String(candidate.name || "") + " " + String(candidate.icon || ""))) return candidate
      var fields = [candidate.id, candidate.startupClass, candidate.icon, candidate.name]
      for (var f = 0; f < fields.length; f++) {
        var field = String(fields[f] || "").toLowerCase()
        if (!field) continue
        for (var k = 0; k < tokens.length; k++) {
          if (field === tokens[k] || field.indexOf(tokens[k]) >= 0) return candidate
        }
      }
    }
    return null
  }
  property var runningIconCache: ({
    appLibrary: null, applications: null, themeRevision: "", values: ({}), count: 0
  })
  function runningAppIcon(entry, appId) {
    var names = []
    if (entry && entry.icon) names.push(String(entry.icon))
    if (appId) names.push(String(appId))
    if (entry && entry.id) names.push(String(entry.id))
    var appLibrary = root.shell ? root.shell.appLibrary : null
    var applications = DesktopEntries.applications ? DesktopEntries.applications.values : []
    var themeRevision = String(appLibrary && appLibrary.themeRevision !== undefined
      ? appLibrary.themeRevision : 0)
    var cache = root.runningIconCache
    if (cache.appLibrary !== appLibrary || cache.applications !== applications
        || cache.themeRevision !== themeRevision) {
      cache.appLibrary = appLibrary
      cache.applications = applications
      cache.themeRevision = themeRevision
      cache.values = ({})
      cache.count = 0
    }
    var key = JSON.stringify(names)
    if (key in cache.values) return cache.values[key]
    var source = ""
    if (appLibrary && typeof appLibrary.iconSource === "function")
      source = appLibrary.iconSource(names.length > 0 ? names : "application-x-executable")
    else {
      for (var i = 0; i < names.length; i++) {
        source = Quickshell.iconPath(names[i], true)
        if (source) break
      }
      if (!source) source = Quickshell.iconPath("application-x-executable", true)
    }
    if (cache.count >= 512) {
      cache.values = ({})
      cache.count = 0
    }
    cache.values[key] = source
    cache.count++
    return source
  }
  readonly property var runningApps: {
    var values = Hyprland.toplevels ? Hyprland.toplevels.values : []
    var groups = []
    var byKey = {}
    for (var i = 0; i < values.length; i++) {
      var toplevel = values[i]
      if (!toplevel) continue
      var wayland = toplevel.wayland
      var ipc = toplevel.lastIpcObject || {}
      var appId = String((wayland && wayland.appId) || ipc["class"] || "").trim()
      if (!appId) continue
      var workspace = toplevel.workspace || null
      var minimized = !!workspace && String(workspace.name || "") === "special:minimized"
      if (wayland && wayland.parent && !minimized) continue
      var address = String(toplevel.address || ipc.address || "").trim()
      if (!address) continue
      var isMediaPlayer = player && IslandMenus.mediaAppMatches(
        appId, player.desktopEntry, player.identity)
      var entry = desktopEntryForAppId(appId)
        || (isMediaPlayer ? desktopEntryForAppId(player.desktopEntry) : null)
      var key = entry && String(entry.id || "") !== "" ? String(entry.id) : appId
      var group = byKey[key]
      if (!group) {
        var label = String((entry && entry.name) || (isMediaPlayer && mediaPlayerName)
          || (wayland && wayland.title) || ipc.title || appId)
        group = {
          key: key, appId: appId, label: label,
          icon: runningAppIcon(entry, appId),
          windows: []
        }
        byKey[key] = group
        groups.push(group)
      }
      var focusOrder = Number(ipc.focusHistoryID)
      if (isNaN(focusOrder)) focusOrder = 9999
      group.windows.push({
        address: address,
        title: String((wayland && wayland.title) || ipc.title || ""),
        minimized: minimized,
        floating: !!ipc.floating,
        pinned: !!ipc.pinned,
        workspaceId: workspace && workspace.id !== undefined ? Number(workspace.id) : -1,
        focusOrder: focusOrder
      })
    }
    return groups
  }
  function trayMatchesApp(item, group) {
    if (!item || !group) return false
    var candidates = [
      root.trayLabel(item).replace(/[^a-z0-9]/gi, "").toLowerCase(),
      String(item.title || "").replace(/[^a-z0-9]/gi, "").toLowerCase(),
      String(item.id || "").split("_")[0].replace(/[^a-z0-9]/gi, "").toLowerCase()
    ]
    var names = [group.label, group.appId, group.key]
    for (var n = 0; n < names.length; n++) {
      var hay = String(names[n] || "").replace(/\.desktop$/i, "").replace(/[^a-z0-9]/gi, "").toLowerCase()
      if (hay.length < 3) continue
      for (var c = 0; c < candidates.length; c++) {
        var token = candidates[c]
        if (token.length >= 3 && (token === hay || hay.indexOf(token) >= 0 || token.indexOf(hay) >= 0))
          return true
      }
    }
    return false
  }
  readonly property var appRowItems: {
    var groups = runningApps
    var trays = trayItems
    var used = {}
    var out = []
    for (var g = 0; g < groups.length; g++) {
      var group = groups[g]
      var tray = null
      for (var t = 0; t < trays.length; t++) {
        if (used[t]) continue
        if (trayMatchesApp(trays[t], group)) { used[t] = true; tray = trays[t]; break }
      }
      out.push({
        kind: "app", key: group.key, label: group.label, icon: group.icon,
        glyph: "󰀻", trayItem: tray, windows: group.windows
      })
    }
    for (var j = 0; j < trays.length; j++) {
      if (used[j]) continue
      out.push({
        kind: "tray", key: String(trays[j].id || ("tray-" + j)), label: trayLabel(trays[j]),
        icon: String(trays[j].icon || ""), glyph: "󰀻", trayItem: trays[j], windows: []
      })
    }
    return out
  }
  // Flattened open windows for the launcher's window search. One item per
  // window, so two Chromium windows are two rows with their own titles.
  readonly property var launcherWindowItems: {
    var groups = runningApps
    var out = []
    for (var g = 0; g < groups.length; g++) {
      var group = groups[g]
      for (var w = 0; w < group.windows.length; w++) {
        var win = group.windows[w]
        var title = String(win.title || "").trim()
        out.push({
          key: "window:" + String(win.address || ""),
          kind: "window",
          title: title !== "" ? title : group.label,
          subtitle: group.label + (win.minimized ? " · minimized" : ""),
          label: group.label,
          appLabel: group.label,
          appId: group.appId,
          icon: group.icon,
          glyph: "󰖲",
          address: win.address,
          minimized: !!win.minimized,
          focusOrder: win.focusOrder
        })
      }
    }
    return out
  }
  function windowAddress(win) {
    var address = String((win && win.address) || "").trim()
    if (!address) return ""
    if (address.indexOf("0x") !== 0) address = "0x" + address
    return /^0x[0-9a-f]+$/i.test(address) ? address : ""
  }
  // Bring a window to the focused workspace and raise it. Minimized windows
  // wait on the special:minimized workspace, so they move back first.
  function focusWindow(win) {
    var address = windowAddress(win)
    if (!address) return
    var target = 'window = "address:' + address + '"'
    if (win && win.minimized) {
      var monitor = Hyprland.focusedMonitor
      var ws = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (ws >= 1)
        Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + ws + '", ' + target + ' })')
    }
    Hyprland.dispatch('hl.dsp.focus({ ' + target + ' })')
    Hyprland.dispatch('hl.dsp.window.alter_zorder({ mode = "top", ' + target + ' })')
  }
  function closeWindow(win) {
    var address = windowAddress(win)
    if (!address) return
    Hyprland.dispatch('hl.dsp.window.close({ window = "address:' + address + '" })')
  }
  function mostRecentWindow(app) {
    if (!app || !app.windows || app.windows.length === 0) return null
    var win = app.windows[0]
    for (var i = 1; i < app.windows.length; i++)
      if (Number(app.windows[i].focusOrder) < Number(win.focusOrder)) win = app.windows[i]
    return win
  }
  function activateRunningApp(app) {
    focusWindow(mostRecentWindow(app))
  }
  function closeRunningApp(app) {
    closeWindow(mostRecentWindow(app))
  }
  function appRowTip(item) {
    if (!item) return ""
    var label = String(item.label || "")
    if (item.kind !== "app") return label
    var wins = item.windows || []
    if (wins.length === 0) return label
    if (wins.length > 1) return label + " · " + wins.length + " windows"
    var title = String(wins[0].title || "").trim()
    return title !== "" && title !== label ? label + " — " + title : label
  }
  readonly property bool trayRowVisible: appRowItems.length > 0
  readonly property var trayVisibleItems: appRowItems.length > 12 ? appRowItems.slice(0, 11) : appRowItems
  readonly property int trayOverflow: Math.max(0, appRowItems.length - trayVisibleItems.length)
  function trayLabel(item) {
    if (!item) return ""
    var tip = String(item.tooltipTitle || "").trim()
    if (tip !== "") return tip
    var title = String(item.title || "").trim()
    if (title !== "") return title
    var id = String(item.id || "")
    var slash = id.lastIndexOf("/")
    return slash !== -1 ? id.substring(slash + 1) : id
  }
  property var trayMenuOwner: null
  property var trayMenuStack: []
  property int trayNavIndex: -1
  // A running app's window list reuses the tray menu card. The two are
  // mutually exclusive: opening one closes the other.
  property var windowMenuApp: null
  readonly property bool trayMenuOpen: trayMenuOwner !== null || windowMenuApp !== null
  readonly property int trayMenuDepth: trayMenuStack.length
  // The move-to-workspace level lays its numbered workspaces out sideways
  // instead of as a tall list; its opener carries the window being moved.
  readonly property bool trayWindowMoveOpen: windowMenuApp !== null && trayMenuDepth > 0
    && !!(trayMenuStack[trayMenuDepth - 1].opener || {}).windowMove
  readonly property var trayMoveWindow: trayWindowMoveOpen
    ? trayMenuStack[trayMenuDepth - 1].opener.window : null
  readonly property var trayMenuEntries: {
    var model = trayMenuDepth > 0 ? trayMenuStack[trayMenuDepth - 1].opener.children
      : trayMenuOpener.children
    return model && model.values ? model.values : []
  }
  readonly property string trayMenuTitle: {
    if (trayMenuDepth > 0) return String(trayMenuStack[trayMenuDepth - 1].title || "")
    if (windowMenuApp) return String(windowMenuApp.label || "")
    if (!trayMenuOwner) return ""
    var title = String(trayMenuOwner.title || "").trim()
    return title !== "" ? title : trayLabel(trayMenuOwner)
  }
  // The menu holds a snapshot; follow the live group so a window that closes
  // from its row leaves the list instead of lingering.
  readonly property var windowMenuLiveApp: {
    if (!windowMenuApp) return null
    var key = String(windowMenuApp.key || "")
    var items = appRowItems
    for (var i = 0; i < items.length; i++) {
      var item = items[i]
      if (item.kind === "app" && String(item.key || "") === key) return item
    }
    return null
  }
  onRunningAppsChanged: {
    if (windowMenuApp && !windowMenuLiveApp) closeTrayMenu()
    if (appPipAddresses.length > 0) {
      var alive = appPipAddresses.filter(function(addr) {
        return findPipToplevelByAddress(addr) !== null
      })
      if (alive.length !== appPipAddresses.length) appPipAddresses = alive
    }
  }
  function windowMenuRows() {
    var app = windowMenuLiveApp || windowMenuApp
    var wins = app && app.windows ? app.windows : []
    var out = []
    for (var i = 0; i < wins.length; i++) {
      var win = wins[i]
      var title = String(win.title || "").trim()
      out.push({
        isSeparator: false, enabled: true, hasChildren: false,
        buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked,
        text: title !== "" ? title : String(app.label || "Window"),
        icon: "", glyph: "󰖲", window: win, isWindowRow: true
      })
    }
    var tray = app ? app.trayItem : null
    if (tray && tray.hasMenu) {
      out.push({
        isSeparator: true, enabled: false, hasChildren: false,
        buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked,
        text: "", icon: "", glyph: ""
      })
      out.push({
        isSeparator: false, enabled: true, hasChildren: true,
        buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked,
        text: "App menu", icon: "", glyph: "󰍜", trayOwner: tray
      })
    }
    return out
  }
  // The actions one window offers, as menu rows for the same card. Floating
  // and pinned carry their current state as a check; "Move to workspace"
  // opens a second level listing the numbered workspaces.
  function windowActionRows(win) {
    function row(text, action) {
      return {
        isSeparator: false, enabled: true, hasChildren: false,
        buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked,
        text: text, icon: "", glyph: "", window: win, action: action
      }
    }
    function separator() {
      return {
        isSeparator: true, enabled: false, hasChildren: false,
        buttonType: QsMenuButtonType.None, checkState: Qt.Unchecked,
        text: "", icon: "", glyph: ""
      }
    }
    var out = []
    out.push(row(win.minimized ? "Restore" : "Minimize", "minimize"))
    var floating = row("Floating", "toggleFloating")
    floating.glyph = win.floating ? "󰄬" : ""
    out.push(floating)
    var pinned = row("Pinned", "togglePin")
    pinned.glyph = win.pinned ? "󰄬" : ""
    out.push(pinned)
    var bare = normalizeWindowAddress(win.address)
    var pip = row("Picture-in-picture", "togglePip")
    pip.glyph = root.hasAppPip(bare) ? "󰄬" : ""
    pip.enabled = bare !== "" && root.findPipToplevelByAddress(win.address) !== null
    out.push(pip)
    out.push(separator())
    var workspaces = []
    for (var id = 1; id <= 10; id++) {
      var ws = row(String(id), "moveToWorkspace")
      ws.workspaceId = id
      ws.glyph = id === Number(win.workspaceId) ? "󰄬" : ""
      workspaces.push(ws)
    }
    var move = row("Move to workspace", "")
    move.hasChildren = true
    move.children = workspaces
    out.push(move)
    out.push(separator())
    var close = row("Close window", "close")
    close.glyph = "󰅖"
    out.push(close)
    return out
  }
  // Quickshell's per-window IPC object does not refresh on float/pin
  // changes, so the checks would lag the real state. Fetch the window's
  // fresh state from the compositor when its actions open, and fall back
  // to the snapshot when that fails.
  property var pendingWinActions: null
  Process {
    id: winPropsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var pending = root.pendingWinActions
        root.pendingWinActions = null
        if (!pending) return
        var win = pending.win
        try {
          var list = JSON.parse(text)
          var bare = String(win.address || "").replace(/^0x/, "")
          for (var i = 0; i < list.length; i++) {
            var c = list[i]
            if (String(c.address || "").replace(/^0x/, "") !== bare) continue
            win = Object.assign({}, win, {
              floating: !!c.floating,
              pinned: !!c.pinned,
              minimized: !!(c.workspace && String(c.workspace.name || "") === "special:minimized"),
              workspaceId: c.workspace ? Number(c.workspace.id) : win.workspaceId,
              title: String(c.title || win.title || "")
            })
            break
          }
        } catch (e) { /* keep the snapshot */ }
        root.trayMenuStack = [{ opener: { children: root.windowActionRows(win) },
                                title: pending.title }]
        if (trayMenuList) trayMenuList.contentY = 0
      }
    }
  }
  // The chevron on a window row: the same card, one level down, listing what
  // can be done with that window. Plain stack entries (no QsMenuOpener) —
  // the stack's destroy calls already guard for that.
  function openWindowActions(entry) {
    if (!entry || !entry.window) return
    pendingWinActions = { win: entry.window, title: String(entry.text || "") }
    if (!winPropsProc.running) winPropsProc.running = true
  }
  function enterWindowSubmenu(entry, title) {
    if (!entry) return
    var children = entry.children || []
    var name = String(title || "")
    var win = entry.window
    // Defer the push out of the clicked row's own handler: swapping the
    // repeater model while that delegate is being torn down leaves the
    // model stale (Qt rejects the assignment), so the card would keep
    // showing this level instead of the workspace list.
    Qt.callLater(function() {
      var stack = root.trayMenuStack.slice()
      stack.push({ opener: { children: children, windowMove: true, window: win }, title: name })
      root.trayMenuStack = stack
      if (root.trayMenuList) root.trayMenuList.contentY = 0
    })
  }
  function performWindowAction(action, win, workspaceId) {
    if (!win) return
    if (action === "close") { closeWindow(win); return }
    if (action === "minimize") {
      if (win.minimized) focusWindow(win)
      else {
        // The stock helper tags the window with the workspace it came from
        // so the dock can bring it back there, then moves it away.
        var bare = windowAddress(win)
        if (bare !== "") Quickshell.execDetached(["omarchy-hyprland-window-minimize", bare])
      }
      return
    }
    if (action === "togglePip") {
      root.toggleAppPip(win.address)
      return
    }
    var address = windowAddress(win)
    if (!address) return
    var target = 'window = "address:' + address + '"'
    if (action === "toggleFloating")
      Hyprland.dispatch('hl.dsp.window.float({ action = "toggle", ' + target + ' })')
    else if (action === "togglePin") {
      // Pinning requires a floating window; float first when pinning a tiled one.
      if (!win.pinned && !win.floating)
        Hyprland.dispatch('hl.dsp.window.float({ action = "on", ' + target + ' })')
      Hyprland.dispatch('hl.dsp.window.pin({ ' + target + ' })')
    }
    else if (action === "moveToWorkspace")
      Hyprland.dispatch('hl.dsp.window.move({ workspace = "'
        + String(Math.round(Number(workspaceId))) + '", follow = false, ' + target + ' })')
  }
  // A bound property, not a function: several bindings (the delegate
  // model, the card height, keyboard navigation) read the rows, and each
  // read used to rebuild them from scratch.
  readonly property var trayMenuRows: {
    if (windowMenuApp) {
      if (trayMenuDepth === 0) return windowMenuRows()
      var kids = trayMenuStack[trayMenuDepth - 1].opener.children
      // A nested array that travelled through a delegate model comes back
      // array-like (length, no Array.isArray), and its .values is a method,
      // not the rows. Copy by index instead of trusting either shape.
      if (kids && typeof kids.length === "number") {
        var rows = []
        for (var i = 0; i < kids.length; i++) rows.push(kids[i])
        return rows
      }
      return kids && kids.values ? kids.values : []
    }
    var entries = trayMenuEntries
    var out = []
    var ownerTitle = String(trayMenuOwner ? (trayMenuOwner.title || "") : "").toLowerCase()
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i]
      if (!entry) continue
      if (trayMenuDepth === 0 && i === 0 && entry.hasChildren
          && String(entry.text || "").toLowerCase() === ownerTitle) continue
      if (trayMenuDepth === 0 && i <= 1 && entry.isSeparator) continue
      out.push(entry)
    }
    return out
  }
  Component { id: trayOpenerComponent; QsMenuOpener {} }
  function resetTrayMenu() {
    var openers = trayMenuStack
    trayMenuStack = []
    for (var i = openers.length - 1; i >= 0; i--) {
      var opener = openers[i].opener
      if (opener && typeof opener.destroy === "function") opener.destroy()
    }
  }
  function openTrayMenu(item) {
    if (!item) return
    if (!item.hasMenu) {
      Quickshell.execDetached(["omarchy-tray-context-menu", String(item.id || "")])
      return
    }
    if (!item.menu) return
    if (settingsMenuOpen) closeSettingsMenu()
    resetTrayMenu()
    windowMenuApp = null
    trayMenuOwner = item
    leaveTimer.stop()
    endTakeover()
    peek = false
    peekTimer.stop()
    Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
  }
  // A running app's windows, listed in the same card as a tray menu. Clicking
  // a row focuses that window; its chevron opens what can be done with it
  // (minimize, float, pin, move, close) and the trailing close button ends it.
  function openWindowMenu(app) {
    if (!app || !app.windows || app.windows.length === 0) return
    if (settingsMenuOpen) closeSettingsMenu()
    resetTrayMenu()
    trayMenuOwner = null
    windowMenuApp = app
    leaveTimer.stop()
    endTakeover()
    peek = false
    peekTimer.stop()
    Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
  }
  function closeTrayMenu() {
    resetTrayMenu()
    trayMenuOwner = null
    windowMenuApp = null
  }
  function enterTraySubmenu(entry, title) {
    if (!entry) return
    var opener = trayOpenerComponent.createObject(root, { menu: entry })
    if (!opener) return
    var stack = trayMenuStack.slice()
    stack.push({ opener: opener, title: String(title || "") })
    trayMenuStack = stack
    if (trayMenuList) trayMenuList.contentY = 0
  }
  function leaveTraySubmenu() {
    if (trayMenuStack.length === 0) return
    var stack = trayMenuStack.slice()
    var top = stack.pop()
    trayMenuStack = stack
    if (top.opener && typeof top.opener.destroy === "function") top.opener.destroy()
    if (trayMenuList) trayMenuList.contentY = 0
  }
  function pressTrayItem(item, button) {
    if (!item) return
    if (button === Qt.RightButton) openTrayMenu(item)
    else if (button === Qt.MiddleButton) item.secondaryActivate()
    else if (item.onlyMenu) openTrayMenu(item)
    else item.activate()
  }
  function triggerTrayEntry(entry) {
    if (!entry || entry.isSeparator || !entry.enabled) return
    if (entry.action) {
      performWindowAction(entry.action, entry.window, entry.workspaceId)
      closeTrayMenu()
      return
    }
    if (entry.trayOwner) { openTrayMenu(entry.trayOwner); return }
    if (entry.hasChildren && entry.window) { enterWindowSubmenu(entry, entry.text); return }
    if (entry.window) {
      focusWindow(entry.window)
      closeTrayMenu()
      return
    }
    if (entry.hasChildren) { enterTraySubmenu(entry, entry.text); return }
    entry.triggered()
    closeTrayMenu()
  }
  // Keyboard navigation for the tray/window menu. -1 is no selection yet;
  // arrows move between the enabled rows and wrap around, and hovering a
  // row selects it the same way. Right enters a submenu row, Left leaves
  // one level (in the sideways workspace picker it moves between chips
  // first, and leaves from the first chip).
  function trayNavIndexes() {
    var rows = trayMenuRows
    var out = []
    for (var i = 0; i < rows.length; i++)
      if (rows[i] && !rows[i].isSeparator && rows[i].enabled) out.push(i)
    return out
  }
  function trayNavMove(delta) {
    var indexes = trayNavIndexes()
    if (indexes.length === 0) { trayNavIndex = -1; return }
    var pos = indexes.indexOf(trayNavIndex)
    if (pos < 0) pos = delta > 0 ? -1 : 0
    trayNavIndex = indexes[(pos + delta + indexes.length) % indexes.length]
  }
  function trayNavCurrent() {
    var rows = trayMenuRows
    return trayNavIndex >= 0 && trayNavIndex < rows.length ? rows[trayNavIndex] : null
  }
  // The same for the notification history list, keeping the selection
  // scrolled into view.
  function notifNavMove(delta) {
    var count = notificationEntries.length
    if (count === 0) { notifNavIndex = -1; return }
    var pos = notifNavIndex
    if (pos < 0 || pos >= count) pos = delta > 0 ? -1 : 0
    notifNavIndex = (pos + delta + count) % count
    if (notifList) {
      var top = notifNavIndex * 46
      var bottom = top + 44
      if (top < notifList.contentY) notifList.contentY = top
      else if (bottom > notifList.contentY + notifList.height)
        notifList.contentY = bottom - notifList.height
    }
  }
  function notifNavCurrent() {
    return notifNavIndex >= 0 && notifNavIndex < notificationEntries.length
      ? notificationEntries[notifNavIndex] : null
  }
  // Clipboard history: the clipboard plugin's archive file, newest first.
  // The copy helpers address entries by their index in that file, so the
  // parsed rows keep it. Clicking (or Enter) copies through the same
  // helpers the plugin's own panel uses, without pasting into the app.
  property var clipboardEntries: []
  property string clipQuery: ""
  property int clipNavIndex: -1
  // Clipboard deletions and pins live here, keyed by entry content (see
  // ClipboardModel.entryKey), so the plugin's own file stays untouched.
  property var clipHiddenKeys: []
  property var clipPinnedKeys: []
  // First-seen epoch per entry key: the history file has no timestamps,
  // so bulk clearing ages entries from when Island first saw them.
  property var clipSeenAt: ({})
  property bool clipPurgeArmed: false
  Timer {
    id: clipPurgeTimer
    interval: 3000
    onTriggered: root.clipPurgeArmed = false
  }
  property string clipPreviewSrc: ""
  property real clipPreviewX: 0
  property real clipPreviewY: 0
  readonly property var clipFilteredEntries: {
    var visible = root.clipboardEntries.filter(function(e) {
      return root.clipHiddenKeys.indexOf(ClipboardModel.entryKey(e)) < 0
    })
    var filtered = ClipboardModel.filterEntries(visible, root.clipQuery, 0)
    var pinned = []
    var rest = []
    for (var i = 0; i < filtered.length; i++)
      (root.clipPinnedKeys.indexOf(ClipboardModel.entryKey(filtered[i])) >= 0 ? pinned : rest).push(filtered[i])
    return pinned.concat(rest).slice(0, 100)
  }
  FileView {
    id: clipHistoryFile
    path: root.homeDir + "/.local/state/omarchy/clipboard-history.json"
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.clipboardEntries = ClipboardModel.parseHistory(text(), 200)
      root.stampClipboardSeen()
    }
    onLoadFailed: root.clipboardEntries = []
    onFileChanged: reload()
  }
  function clipNavMove(delta) {
    var count = clipFilteredEntries.length
    if (count === 0) { clipNavIndex = -1; return }
    var pos = clipNavIndex
    if (pos < 0 || pos >= count) pos = delta > 0 ? -1 : 0
    clipNavIndex = (pos + delta + count) % count
    if (clipList) {
      var top = clipNavIndex * 46
      var bottom = top + 44
      if (top < clipList.contentY) clipList.contentY = top
      else if (bottom > clipList.contentY + clipList.height)
        clipList.contentY = bottom - clipList.height
    }
  }
  function clipNavCurrent() {
    return clipNavIndex >= 0 && clipNavIndex < clipFilteredEntries.length
      ? clipFilteredEntries[clipNavIndex] : null
  }
  function clipActivateCurrent() {
    var entry = clipNavCurrent()
    if (entry) copyClipboardEntry(entry)
  }
  function isClipPinned(entry) {
    return clipPinnedKeys.indexOf(ClipboardModel.entryKey(entry)) >= 0
  }
  function toggleClipPin(entry) {
    var key = ClipboardModel.entryKey(entry)
    if (key === "") return
    clipPinnedKeys = clipPinnedKeys.indexOf(key) >= 0
      ? clipPinnedKeys.filter(function(k) { return k !== key })
      : clipPinnedKeys.concat([key]).slice(-1000)
    saveIslandState()
  }
  function hideClipboardEntry(entry) {
    var key = ClipboardModel.entryKey(entry)
    if (key === "") return
    if (clipHiddenKeys.indexOf(key) < 0)
      clipHiddenKeys = clipHiddenKeys.concat([key]).slice(-1000)
    clipPinnedKeys = clipPinnedKeys.filter(function(k) { return k !== key })
    saveIslandState()
  }
  function stampClipboardSeen() {
    var stamped = ClipboardModel.stampSeen(root.clipSeenAt, root.clipboardEntries,
      Math.floor(Date.now() / 1000))
    if (JSON.stringify(stamped) !== JSON.stringify(root.clipSeenAt)) {
      root.clipSeenAt = stamped
      saveIslandState()
    }
  }
  function clipPurgeCandidates() {
    return ClipboardModel.purgeKeys(root.clipboardEntries, root.clipSeenAt,
      root.clipPinnedKeys, root.clipHiddenKeys, Math.floor(Date.now() / 1000), 7 * 86400)
  }
  function clipPurgeLabel() {
    if (root.clipPurgeArmed) return strings.t("clipboard.purgeConfirm")
    var n = root.clipPurgeCandidates().length
    return strings.t("clipboard.purgeOld") + (n > 0 ? " (" + n + ")" : "")
  }
  function purgeOldClipboard() {
    if (!root.clipPurgeArmed) {
      if (root.clipPurgeCandidates().length === 0) return
      root.clipPurgeArmed = true
      root.clipPurgeTimer.restart()
      return
    }
    var keys = root.clipPurgeCandidates()
    root.clipPurgeArmed = false
    root.clipPurgeTimer.stop()
    if (keys.length === 0) return
    var hidden = root.clipHiddenKeys.slice()
    for (var i = 0; i < keys.length; i++)
      if (hidden.indexOf(keys[i]) < 0) hidden.push(keys[i])
    root.clipHiddenKeys = hidden.slice(-1000)
    saveIslandState()
  }
  function copyClipboardEntry(entry) {
    if (!entry) return
    closeSettingsMenu()
    if (entry.type === "image")
      Quickshell.execDetached(["omarchy-clipboard-paste-file", "--copy-only",
        String(entry.mime || "image/png"), String(entry.path || "")])
    else
      Quickshell.execDetached(["omarchy-clipboard-paste-text", "--copy-only",
        "--history-index", String(entry.index)])
  }
  function trayIconSymbolic(icon) {
    var name = String(icon || "").split("?")[0]
    return name.slice(-9) === "-symbolic"
  }
  onTrayMenuOpenChanged: {
    applyLyricsTakeover()
    if (trayMenuOpen) {
      trayNavIndex = -1
      Qt.callLater(function() { if (keyCatcher) keyCatcher.forceActiveFocus() })
    }
  }
  onTrayMenuDepthChanged: trayNavIndex = -1
  onTrayItemsChanged: if (trayMenuOwner && trayItems.indexOf(trayMenuOwner) === -1) closeTrayMenu()
  // ---- Native controls: the same services the bar's own panels use.
  readonly property var netDevices: Networking.devices ? Networking.devices.values : []
  function findNetDevice(type) {
    var fallback = null
    for (var i = 0; i < netDevices.length; i++) {
      var d = netDevices[i]
      if (!d || d.type !== type) continue
      if (d.connected) return d
      if (!fallback) fallback = d
    }
    return fallback
  }
  readonly property var wifiDevice: findNetDevice(DeviceType.Wifi)
  readonly property var connectedWifi: {
    var nets = wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
    for (var i = 0; i < nets.length; i++) if (nets[i] && nets[i].connected) return nets[i]
    return null
  }
  readonly property bool wifiTogglable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property string wifiLabel: !wifiTogglable ? "Network unavailable"
    : !Networking.wifiEnabled ? "Wi-Fi off"
    : (connectedWifi && connectedWifi.name) ? String(connectedWifi.name)
    : (wifiDevice && wifiDevice.connected) ? "Connected"
    : "Not connected"
  // ---- Uplink, preferred route and Tailscale. Quickshell's Networking API
  //      says which interfaces are connected but not which carries the
  //      default route, so one bounded snapshot (network-info.sh) fills the
  //      gap when the network menu opens or devices change under it; nothing
  //      polls while the menu is shut, except to keep a preferred wired
  //      route honoured when a cable or tether appears.
  property bool preferWired: false
  property var networkInfo: ({})
  property var tailscaleInfo: ({ present: false, running: false, online: false, state: "", ip: "", hostname: "", exitNode: false })
  property bool tailscaleBusy: false
  property var networkLinks: ({ wiredCon: "", wiredDev: "", wifiCon: "", wifiDev: "" })
  property string preferWiredKey: ""
  property double networkInfoAt: 0
  Timer {
    id: networkRefreshTimer
    interval: 1200
    onTriggered: root.refreshNetworkInfo(true)
  }
  Process {
    id: networkInfoProc
    command: [root.networkInfoScript]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.applyNetworkInfo(text) }
  }
  Process {
    id: tailscaleToggleProc
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: { root.tailscaleBusy = false; networkRefreshTimer.restart() }
  }
  function refreshNetworkInfo(force) {
    if (networkInfoProc.running) return
    var now = Date.now()
    if (!force && root.networkInfoAt > 0 && now - root.networkInfoAt < 4000) return
    root.networkInfoAt = now
    networkInfoProc.running = true
  }
  function applyNetworkInfo(raw) {
    var parsed = NetworkModel.parseNetworkInfo(raw)
    root.networkInfo = parsed
    root.tailscaleInfo = parsed.tailscale
    root.networkLinks = NetworkModel.preferLinks(parsed.connections)
    if (root.preferWired) root.maybeApplyPreferWired()
    else if (root.preferWiredKey !== "") root.applyPreferWiredMode(false)
  }
  onNetDevicesChanged: {
    if (root.preferWired || (root.settingsMenuOpen && root.settingsFocus === "wifi"))
      root.refreshNetworkInfo(false)
  }
  function preferLinkKey(links) {
    return String(links.wiredCon || "") + "|" + String(links.wiredDev || "")
      + "|" + String(links.wifiCon || "") + "|" + String(links.wifiDev || "")
  }
  function applyPreferWiredMode(on) {
    var links = root.networkLinks || {}
    if (on) {
      if (!links.wiredCon) return
      var key = root.preferLinkKey(links)
      if (key === root.preferWiredKey) return
      root.preferWiredKey = key
    } else {
      if (!links.wiredCon && !links.wifiCon) return
      root.preferWiredKey = ""
    }
    Quickshell.execDetached([root.networkPreferScript, on ? "on" : "off",
      String(links.wiredCon || ""), String(links.wiredDev || ""),
      String(links.wifiCon || ""), String(links.wifiDev || "")])
    networkRefreshTimer.restart()
  }
  function maybeApplyPreferWired() {
    if (root.preferWired) root.applyPreferWiredMode(true)
  }
  function togglePreferWired() {
    root.preferWired = !root.preferWired
    root.saveIslandState()
    if (root.preferWired) {
      root.refreshNetworkInfo(true)
      root.maybeApplyPreferWired()
    } else if (root.networkLinks.wiredCon || root.networkLinks.wifiCon) {
      root.applyPreferWiredMode(false)
    } else {
      // No active profiles known yet; the refresh callback restores once
      // network-info.sh reports them.
      root.refreshNetworkInfo(true)
    }
  }
  function tailscaleDetail() {
    var t = root.tailscaleInfo || {}
    if (root.tailscaleBusy) return strings.t("wifi.working")
    if (t.state === "NeedsLogin") return strings.t("wifi.tailscaleLogin")
    if (t.running && t.online) {
      var out = strings.t("wifi.connected")
      if (t.ip) out += " · " + t.ip
      if (t.exitNode) out += " · " + strings.t("wifi.exitNode")
      return out
    }
    if (t.running) return strings.t("wifi.tailscaleConnecting")
    return strings.t("wifi.notConnected")
  }
  function toggleTailscale() {
    var t = root.tailscaleInfo || {}
    if (root.tailscaleBusy || !t.present || tailscaleToggleProc.running) return
    root.tailscaleBusy = true
    tailscaleToggleProc.command = ["tailscale", t.running ? "down" : "up"]
    tailscaleToggleProc.running = true
  }
  // Ethernet interfaces NetworkManager reports — the built-in NIC and a phone
  // sharing its connection over USB both land here, reactively, no polling.
  readonly property var wiredRows: {
    var up = root.networkInfo && root.networkInfo.uplink ? root.networkInfo.uplink : null
    var addrs = root.networkInfo && root.networkInfo.addresses ? root.networkInfo.addresses : ({})
    var out = []
    for (var i = 0; i < netDevices.length; i++) {
      var d = netDevices[i]
      if (!d || d.type !== DeviceType.Wired) continue
      var name = String(d.name || "")
      var isDefault = !!(up && up.iface === name)
      out.push({
        name: name,
        connected: !!d.connected,
        link: d.hasLink === true,
        speed: Number(d.linkSpeed) || 0,
        isDefault: isDefault,
        ip: (addrs[name] && addrs[name].ipv4) || (isDefault && up ? String(up.local || "") : ""),
        gateway: isDefault && up ? String(up.gateway || "") : ""
      })
    }
    out.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.link !== b.link) return a.link ? -1 : 1
      return a.name.localeCompare(b.name)
    })
    return out.slice(0, 3)
  }
  readonly property var connectedWired: {
    for (var i = 0; i < wiredRows.length; i++) if (wiredRows[i].connected) return wiredRows[i]
    return null
  }
  readonly property bool ethernetConnected: connectedWired !== null
  // Pixels the Ethernet block adds above the Wi-Fi list when the network menu
  // is open: header (16) + gap (6) + rows and their spacing, plus the gaps
  // around the block.
  readonly property real wiredMenuExtra: wiredRows.length > 0 ? 26 + 27 * wiredRows.length : 0
  // A Tailscale row under the Wi-Fi list costs one more row when present.
  readonly property real wifiMenuExtra: wiredMenuExtra
    + (root.tailscaleInfo && root.tailscaleInfo.present ? 27 : 0)
  function uplinkDetail(row) {
    var parts = []
    if (row.ip) parts.push(row.ip)
    if (row.gateway) parts.push(strings.t("wifi.via").arg(row.gateway))
    return parts.length ? parts.join(" · ") : strings.t("wifi.defaultRoute")
  }
  function wiredDetail(row) {
    if (!row) return ""
    if (row.connected) {
      if (row.isDefault) return root.uplinkDetail(row)
      var speed = Number(row.speed) || 0
      return strings.t("wifi.connected") + (speed > 0 ? " · " + strings.t("wifi.ethernetSpeed").arg(speed) : "")
    }
    return row.link ? strings.t("wifi.ethernetNotConnected") : strings.t("wifi.ethernetNoCable")
  }
  readonly property string networkStatus: {
    var up = root.networkInfo && root.networkInfo.uplink ? root.networkInfo.uplink : null
    var wifiText = root.wifiLabel
    if (up && root.wifiDevice && up.iface === root.wifiDevice.name) wifiText += " ★"
    if (!root.ethernetConnected) return wifiText
    var ethText = strings.t("wifi.ethernet") + " · " + String(root.connectedWired.name || "")
    if (up && up.iface === root.connectedWired.name) ethText = "★ " + ethText
    return ethText + " · " + wifiText
  }

  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property var btDevices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property string btConnectedName: {
    for (var i = 0; i < btDevices.length; i++) {
      if (btDevices[i] && btDevices[i].connected) {
        return BluetoothModel.deviceLabel(btDevices[i]) || "Connected"
      }
    }
    return ""
  }
  readonly property string btLabel: !btAdapter ? "No adapter"
    : !btAdapter.enabled ? "Bluetooth off"
    : btConnectedName !== "" ? btConnectedName
    : "Not connected"

  // ---- Hidden menus: plain rows rather than live service objects, so a scan
  //      that removes a network cannot leave a delegate holding a wrapper.
  property int menuTick: 0
  Timer {
    interval: 2000
    repeat: true
    running: root.settingsMenuOpen
      && (root.settingsFocus === "wifi" || root.settingsFocus === "bluetooth")
    triggeredOnStart: true
    onTriggered: root.menuTick++
  }
  function wifiSignalGlyph(strength) {
    var s = Number(strength) || 0
    return s >= 0.6 ? "󰤨" : s >= 0.5 ? "󰤥" : s >= 0.4 ? "󰤢" : s >= 0.15 ? "󰤟" : "󰤯"
  }
  function wifiIsSecured(security) {
    return security !== WifiSecurityType.Open && security !== WifiSecurityType.Owe
  }
  readonly property var wifiNetworkRows: {
    var tick = root.menuTick
    if (tick < 0) return []
    var nets = root.wifiDevice && root.wifiDevice.networks ? root.wifiDevice.networks.values : []
    var up = root.networkInfo && root.networkInfo.uplink ? root.networkInfo.uplink : null
    var addrs = root.networkInfo && root.networkInfo.addresses ? root.networkInfo.addresses : ({})
    var wifiName = root.wifiDevice ? String(root.wifiDevice.name || "") : ""
    var rows = []
    for (var i = 0; i < nets.length; i++) {
      var n = nets[i]
      if (!n || !n.name || String(n.name) === "") continue
      if (!n.connected && !n.known && !(Number(n.signalStrength) > 0.05)) continue
      var isConn = !!n.connected
      var isDefault = !!(isConn && up && wifiName !== "" && up.iface === wifiName)
      rows.push({
        ssid: String(n.name),
        connected: isConn,
        known: !!n.known,
        signal: Number(n.signalStrength) || 0,
        secured: root.wifiIsSecured(n.security),
        enterprise: n.security === WifiSecurityType.WpaEap || n.security === WifiSecurityType.Wpa2Eap,
        isDefault: isDefault,
        ip: isDefault ? ((addrs[wifiName] && addrs[wifiName].ipv4) || String(up.local || "")) : "",
        gateway: isDefault ? String(up.gateway || "") : ""
      })
    }
    rows.sort(function(a, b) {
      if (a.connected !== b.connected) return a.connected ? -1 : 1
      if (a.known !== b.known) return a.known ? -1 : 1
      return b.signal - a.signal
    })
    return rows
  }
  function wifiRowDetail(row) {
    if (!row) return ""
    if (row.connected) {
      if (row.isDefault) return root.uplinkDetail(row)
      return strings.t("wifi.connected")
    }
    return row.known ? strings.t("wifi.saved") : (row.secured ? "󰌾" : "")
  }
  function wifiNetworkFor(ssid) {
    var nets = root.wifiDevice && root.wifiDevice.networks ? root.wifiDevice.networks.values : []
    for (var i = 0; i < nets.length; i++)
      if (nets[i] && String(nets[i].name || "") === ssid) return nets[i]
    return null
  }
  function pressWifiRow(row) {
    if (!row) return
    var net = root.wifiNetworkFor(row.ssid)
    if (!net) return
    if (net.connected) {
      var off = ["omarchy-network-wifi", "disconnect"]
      if (root.wifiDevice && root.wifiDevice.name) off = off.concat(["--", root.wifiDevice.name])
      Quickshell.execDetached(off)
      return
    }
    if (!row.known && row.secured) { root.openWifiPrompt(row); return }
    var on = ["omarchy-network-wifi", "connect"]
    if (root.wifiDevice && root.wifiDevice.name) on = on.concat(["--interface", root.wifiDevice.name])
    on = on.concat(["--", row.ssid])
    Quickshell.execDetached(on)
  }
  function forgetWifiNetwork(row) {
    if (!row || row.ssid === "") return
    Quickshell.execDetached(["omarchy-network-wifi", "forget", "--ssid", String(row.ssid)])
  }
  function toggleWifiRadio() {
    Quickshell.execDetached(["omarchy-network-wifi", Networking.wifiEnabled ? "off" : "on"])
  }

  property var btPinnedAddresses: []
  property var btRecentAt: ({})
  function stampBluetoothRecent(address, forceSave) {
    var norm = BluetoothModel.normalizeAddress(address)
    if (norm === "") return
    var now = Math.floor(Date.now() / 1000)
    var prev = Number(btRecentAt[norm] || 0)
    if (!forceSave && now - prev < 60) return
    var next = Object.assign({}, btRecentAt)
    next[norm] = now
    btRecentAt = next
    saveIslandState()
  }
  function toggleBluetoothPin(row) {
    if (!row || !row.address) return
    var norm = BluetoothModel.normalizeAddress(row.address)
    if (norm === "") return
    btPinnedAddresses = btPinnedAddresses.indexOf(norm) >= 0
      ? btPinnedAddresses.filter(function(a) { return a !== norm })
      : btPinnedAddresses.concat([norm]).slice(-200)
    saveIslandState()
  }
  onBtDevicesChanged: {
    for (var i = 0; i < btDevices.length; i++) {
      var d = btDevices[i]
      if (d && d.connected && d.address) stampBluetoothRecent(d.address, false)
    }
  }
  function bluetoothLabel(dev) { return BluetoothModel.deviceLabel(dev) }
  function bluetoothKnown(dev) { return BluetoothModel.isKnown(dev) }
  readonly property var bluetoothRows: {
    var tick = root.menuTick
    if (tick < 0) return []
    return BluetoothModel.buildRows(Bluetooth.devices ? Bluetooth.devices.values : [], {
      scanning: root.btScanning,
      discovering: !!(root.btAdapter && root.btAdapter.discovering),
      maxRows: 50,
      pinnedAddresses: root.btPinnedAddresses,
      recentAt: root.btRecentAt
    })
  }
  function bluetoothDeviceFor(address) {
    var list = Bluetooth.devices ? Bluetooth.devices.values : []
    for (var i = 0; i < list.length; i++)
      if (list[i] && String(list[i].address || "") === address) return list[i]
    return null
  }
  function pressBluetoothRow(row) {
    if (!row || row.address === "") return
    var action = row.connected ? "disconnect" : (row.known ? "connect" : "pair")
    if (action === "connect" || action === "pair") stampBluetoothRecent(row.address, true)
    Quickshell.execDetached(["omarchy-bluetooth", action, "--", row.address])
  }
  function forgetBluetoothDevice(row) {
    if (!row || row.address === "") return
    var norm = BluetoothModel.normalizeAddress(row.address)
    if (norm !== "") {
      if (btPinnedAddresses.indexOf(norm) >= 0)
        btPinnedAddresses = btPinnedAddresses.filter(function(a) { return a !== norm })
      if (btRecentAt[norm]) {
        var next = Object.assign({}, btRecentAt)
        delete next[norm]
        btRecentAt = next
      }
      saveIslandState()
    }
    Quickshell.execDetached(["omarchy-bluetooth", "forget", "--", String(row.address)])
  }
  function toggleBluetoothTrust(row) {
    if (!row || row.address === "") return
    Quickshell.execDetached(["omarchy-bluetooth", row.trusted ? "untrust" : "trust", "--", String(row.address)])
  }
  function toggleBluetoothRadio() {
    if (root.btAdapter) Quickshell.execDetached(["omarchy-bluetooth", root.btAdapter.enabled ? "off" : "on"])
  }
  // Scan only on-demand: system omarchy.bluetooth panel owns persistent discovery.
  // This island requests a single 3-second scan when bluetooth menu opens.
  readonly property bool btScanning: settingsMenuOpen && settingsFocus === "bluetooth"
    && btAdapter !== null && btAdapter.enabled
  property bool btOwesStop: false
  Timer {
    interval: 3000
    repeat: true
    triggeredOnStart: true
    running: root.btScanning && !root.btAdapter.discovering
    onTriggered: {
      root.btOwesStop = true
      root.btAdapter.discovering = true
    }
  }
  // Hard-stop discovery if the user switches away from bluetooth while the
  // first scan is still pending (btOwesStop not yet set).
  Connections {
    target: root.btAdapter
    function onEnabledChanged() {
      if (!root.btAdapter.enabled) {
        root.btAdapter.discovering = false
        root.btOwesStop = false
      }
    }
  }
  Timer {
    interval: 3000
    repeat: true
    running: !root.btScanning && root.btOwesStop
      && root.btAdapter !== null && root.btAdapter.discovering
    onTriggered: root.btAdapter.discovering = false
  }
  Connections {
    target: root.btAdapter
    function onDiscoveringChanged() {
      if (root.btAdapter && !root.btAdapter.discovering) root.btOwesStop = false
    }
  }

  readonly property string settingsTitle: settingsFocus === "wifi" ? strings.t("wifi.title")
    : settingsFocus === "bluetooth" ? strings.t("bluetooth.title")
    : settingsFocus === "weather" ? strings.t("weather.title")
    : settingsFocus === "clocks" ? strings.t("clocks.title")
    : settingsFocus === "agents" ? strings.t("agents.title")
    : settingsFocus === "notifications" ? strings.t("notifications.title")
    : settingsFocus === "clipboard" ? strings.t("clipboard.title")
    : settingsFocus === "timer" ? strings.t("timer.title")
    : settingsFocus === "overlay" ? strings.t("overlay.title")
    : settingsFocus === "displays" ? strings.t("displays.title")
    : strings.t("battery.title")
  readonly property string settingsGlyph: settingsFocus === "wifi"
      ? (root.ethernetConnected ? "󰈀"
        : (root.connectedWifi ? "󰤨" : (Networking.wifiEnabled ? "󰤭" : "󰤮")))
    : settingsFocus === "bluetooth"
      ? (root.btAdapter && root.btAdapter.enabled ? (root.btConnectedName !== "" ? "󰂱" : "󰂯") : "󰂲")
    : settingsFocus === "weather"
      ? (root.weatherReport ? root.weatherReport.glyph : "󰖐")
    : settingsFocus === "clocks" ? "󰥔"
    : settingsFocus === "agents" ? "󱚣"
    : settingsFocus === "notifications" ? "󰂚"
    : settingsFocus === "clipboard" ? "󰅌"
    : settingsFocus === "timer" ? "󰅐"
    : settingsFocus === "overlay" ? "󰖟"
    : settingsFocus === "displays" ? "󰍹"
    : root.batteryGlyph
  readonly property string settingsStatus: settingsFocus === "wifi" ? root.networkStatus
    : settingsFocus === "bluetooth" ? root.btLabel
    : settingsFocus === "weather" ? root.weatherMenuStatus
    : settingsFocus === "clocks" ? root.clocksMenuStatus
    : settingsFocus === "agents" ? root.agentsMenuStatus
    : settingsFocus === "notifications"
      ? (root.notificationEntries.length > 0
         ? strings.tn("notifications.count", root.notificationEntries.length).arg(root.notificationEntries.length)
         : strings.t("notifications.empty"))
    : settingsFocus === "clipboard"
      ? (root.clipboardEntries.length > 0
         ? strings.tn("clipboard.count", root.clipboardEntries.length).arg(root.clipboardEntries.length)
         : strings.t("clipboard.empty"))
    : settingsFocus === "timer"
      ? (root.timerActive ? root.timerFormat(root.timerRemaining) : strings.t("timer.ready"))
    : settingsFocus === "overlay" ? root.overlaySummary
    : settingsFocus === "displays"
      ? strings.tn("displays.count", root.monitorCount).arg(root.monitorCount)
    : root.batteryStateLabel + (root.batteryInfo.rate ? " · " + root.batteryReading("rate") : "")

  // ---- Battery: live UPower state, readings and the persisted 24-hour tally.
  readonly property var batteryDevice: UPower.displayDevice
  readonly property bool batteryPresent: !!(batteryDevice && batteryDevice.isPresent)
  onBatteryPresentChanged: {
    if (batteryPresent) return
    if (settingsFocus === "battery") settingsFocus = "wifi"
    if (pendingSettingsFocus === "battery") pendingSettingsFocus = "wifi"
  }
  readonly property real batteryFraction: batteryPresent
    ? Math.max(0, Math.min(1, Number(batteryDevice.percentage) || 0)) : 0
  readonly property string batteryGlyph: {
    if (!batteryPresent) return "󰂑"
    if (!UPower.onBattery && batteryDevice.state !== UPowerDeviceState.FullyCharged) {
      var chargingIcons = ["󰢜", "󰂆", "󰂇", "󰂈", "󰢝", "󰂉", "󰢞", "󰂊", "󰂋", "󰂅"]
      return chargingIcons[Math.max(0, Math.min(9, Math.floor(batteryFraction * 10)))]
    }
    var icons = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
    return icons[Math.max(0, Math.min(9, Math.floor(batteryFraction * 10)))]
  }
  readonly property bool batteryPageActive: settingsMenuOpen && settingsFocus === "battery"
  readonly property string batteryStateLabel: {
    if (!batteryPresent) return strings.t("battery.notDetected")
    if (batteryDevice.state === UPowerDeviceState.FullyCharged) return strings.t("battery.fullyCharged")
    return UPower.onBattery ? strings.t("battery.discharging") : strings.t("battery.charging")
  }

  // ---- Wireless accessories: UPower lists the headset, mouse, keyboard and
  //      similar devices that report a charge level, and pushes changes over
  //      D-Bus, so this costs no polling. The laptop battery and the AC line
  //      come from the same model and are filtered out.
  function isAccessoryBattery(device) {
    if (!device) return false
    var type = device.type
    if (type === UPowerDeviceType.Battery || type === UPowerDeviceType.LinePower
        || type === UPowerDeviceType.Ups || type === UPowerDeviceType.Monitor
        || type === UPowerDeviceType.Network || type === UPowerDeviceType.Modem) return false
    // Unknown devices are only interesting when they still name themselves;
    // otherwise they are another power supply without a charge level.
    if (type === UPowerDeviceType.Unknown && String(device.model || "") === "") return false
    return true
  }
  readonly property var accessoryDevices: {
    var all = UPower.devices ? UPower.devices.values : []
    var out = []
    for (var i = 0; i < all.length; i++)
      if (root.isAccessoryBattery(all[i])) out.push(all[i])
    return out
  }
  function accessoryGlyph(type) {
    if (type === UPowerDeviceType.Mouse || type === UPowerDeviceType.Touchpad) return "󰍽"
    if (type === UPowerDeviceType.Keyboard) return "󰌌"
    if (type === UPowerDeviceType.Headset || type === UPowerDeviceType.Headphones) return "󰋋"
    if (type === UPowerDeviceType.Speakers || type === UPowerDeviceType.OtherAudio) return "󰓃"
    if (type === UPowerDeviceType.Phone) return "󰏲"
    if (type === UPowerDeviceType.Tablet) return "󰓶"
    if (type === UPowerDeviceType.GamingInput) return "󰊴"
    if (type === UPowerDeviceType.Pen) return "󰏪"
    if (type === UPowerDeviceType.Wearable) return "󰖟"
    return "󰂐"
  }
  function accessoryName(device) {
    if (!device) return strings.t("battery.deviceAccessory")
    var model = String(device.model || "").trim()
    if (model !== "") return model
    var type = device.type
    if (type === UPowerDeviceType.Headset) return strings.t("battery.deviceHeadset")
    if (type === UPowerDeviceType.Headphones) return strings.t("battery.deviceHeadphones")
    if (type === UPowerDeviceType.Mouse) return strings.t("battery.deviceMouse")
    if (type === UPowerDeviceType.Keyboard) return strings.t("battery.deviceKeyboard")
    if (type === UPowerDeviceType.Touchpad) return strings.t("battery.deviceTouchpad")
    if (type === UPowerDeviceType.Speakers || type === UPowerDeviceType.OtherAudio) return strings.t("battery.deviceSpeakers")
    if (type === UPowerDeviceType.Phone) return strings.t("battery.devicePhone")
    if (type === UPowerDeviceType.Tablet) return strings.t("battery.deviceTablet")
    if (type === UPowerDeviceType.GamingInput) return strings.t("battery.deviceGamepad")
    if (type === UPowerDeviceType.Wearable) return strings.t("battery.deviceWatch")
    if (type === UPowerDeviceType.Pen) return strings.t("battery.devicePen")
    return strings.t("battery.deviceAccessory")
  }
  function accessoryPercent(device) {
    var value = Number(device ? device.percentage : 0)
    if (!isFinite(value)) return 0
    return Math.max(0, Math.min(100, Math.round(value * 100)))
  }
  readonly property int accessoryCount: Math.min(3, accessoryDevices.length)

  // ---- Charger arrival: a green fill, a popping bolt and a light sweep.
  readonly property bool acOnline: !UPower.onBattery
  property bool powerReady: false
  property bool lastAcOnline: false
  property real chargeFill: 0
  property real chargePop: 1
  property real chargeSheen: 0
  Timer {
    interval: 2000; running: true; repeat: false
    onTriggered: { root.lastAcOnline = root.acOnline; root.powerReady = true }
  }
  NumberAnimation {
    id: chargeFillAnim
    target: root; property: "chargeFill"
    from: 0; to: root.batteryFraction
    duration: 900; easing.type: Easing.OutCubic
  }
  NumberAnimation {
    id: chargePopAnim
    target: root; property: "chargePop"
    from: 0.4; to: 1
    duration: 480; easing.type: Easing.OutBack
  }
  SequentialAnimation {
    id: chargeSheenAnim
    loops: 2
    NumberAnimation {
      target: root; property: "chargeSheen"
      from: 0; to: 1; duration: 750; easing.type: Easing.InOutQuad
    }
    PauseAnimation { duration: 180 }
  }
  readonly property string chargeTitle: batteryDevice && batteryDevice.state === UPowerDeviceState.FullyCharged
    ? strings.t("battery.fullyCharged") : strings.t("battery.charging")
  readonly property string powerSubtitle: {
    var pct = Math.round(root.batteryFraction * 100) + "%"
    var reading = root.batteryReading("time")
    return reading && reading !== "—" ? pct + " · " + reading : pct
  }
  function playChargingArrival() {
    var ms = batteryDevice && batteryDevice.state === UPowerDeviceState.FullyCharged ? 3200 : 4200
    showTakeover("charging", "", chargeTitle, "", batteryFraction, ms)
    if (takeover !== "charging") return
    chargeFill = 0
    chargePop = 0.45
    chargeSheen = 0
    chargeFillAnim.restart()
    chargePopAnim.restart()
    chargeSheenAnim.restart()
  }
  onAcOnlineChanged: {
    if (!powerReady || !batteryPresent) return
    if (acOnline === lastAcOnline) return
    lastAcOnline = acOnline
    refreshBattery()
    if (acOnline) playChargingArrival()
    else {
      chargeFill = batteryFraction
      showTakeover("unplugged", "", strings.t("battery.onBattery"), "", batteryFraction, 2400)
    }
  }

  property var batteryInfo: ({})
  property var batteryUsage: ({})
  property var batteryHistory: ({ columns: [], screen: 0, used: 0 })
  property var powerProfiles: []
  property string activePowerProfile: ""
  readonly property string batteryStateDir: {
    var stateHome = Quickshell.env("XDG_STATE_HOME")
    if (!stateHome) stateHome = Quickshell.env("HOME") + "/.local/state"
    return stateHome + "/omarchy/battery"
  }
  FileView {
    id: batteryUsageFile
    path: root.batteryStateDir + "/usage.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var raw = text()
      if (raw.length > 65536) return
      try {
        var parsed = JSON.parse(raw)
        if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return
        root.batteryUsage = parsed
        root.batteryHistory = BatteryModel.usageSummary(parsed, Math.floor(Date.now() / 1000))
      } catch (e) { /* keep the last valid history while the file is replaced */ }
    }
  }
  Process {
    id: batteryStatusProc
    command: ["omarchy-battery-status", "--shell"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var parsed = BatteryModel.parseStatus(text)
        if (Object.keys(parsed).length > 0) root.batteryInfo = parsed
      }
    }
  }
  Process {
    id: powerProfilesProc
    command: ["powerprofilesctl", "list"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.powerProfiles = BatteryModel.parseProfiles(text) }
  }
  Process {
    id: activePowerProfileProc
    command: ["powerprofilesctl", "get"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var profile = text.trim()
        if (/^[A-Za-z0-9_-]{1,32}$/.test(profile)) root.activePowerProfile = profile
      }
    }
  }
  Process { id: setPowerProfileProc }
  function refreshBattery() {
    if (batteryPresent && !batteryStatusProc.running) batteryStatusProc.running = true
    if (!powerProfilesProc.running) powerProfilesProc.running = true
    if (!activePowerProfileProc.running) activePowerProfileProc.running = true
    batteryUsageFile.reload()
    batteryHistory = BatteryModel.usageSummary(batteryUsage, Math.floor(Date.now() / 1000))
  }
  function batteryReading(key) {
    return BatteryModel.localizeReading(batteryInfo[key] || "", function(value, decimals) {
      return Commons.I18n.formatNumber(value, decimals)
    })
  }
  function setPowerProfile(profile) {
    if (powerProfiles.indexOf(profile) < 0 || setPowerProfileProc.running) return
    activePowerProfile = profile
    setPowerProfileProc.command = ["omarchy-powerprofiles-set", UPower.onBattery ? "battery" : "ac", profile]
    setPowerProfileProc.running = true
    powerProfileRecheck.restart()
  }
  Timer {
    interval: 30000
    running: root.batteryPageActive
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshBattery()
  }
  Timer { id: powerProfileRecheck; interval: 1500; onTriggered: root.refreshBattery() }
  onBatteryPageActiveChanged: if (batteryPageActive) refreshBattery()

  // ---- Tooltips: hover an item and its name appears under the pill.
  property string tipText: ""
  property string tipPending: ""
  property var tipItem: null
  property real tipCx: 0
  function showTip(text, item) { tipItem = item; tipPending = text; tipTimer.restart() }
  function hideTip(item) { if (tipItem === item) { tipItem = null; tipTimer.stop(); tipText = "" } }
  Timer {
    id: tipTimer
    interval: 280
    onTriggered: {
      if (!root.tipItem) return
      root.tipCx = root.tipItem.mapToItem(win.contentItem, root.tipItem.width / 2, 0).x
      root.tipText = root.tipPending
    }
  }
  onPageChanged: { tipItem = null; tipText = "" }
  onTakeoverChanged: {
    tipItem = null
    tipText = ""
    applyLyricsTakeover()
  }

  // ---- Ambient glow: what the island is currently telling you, in a colour.
  readonly property color glowColor: {
    if (takeover === "notif" || takeover === "screenshot" || takeover === "timer"
        || takeover === "lyrics") return accent
    if (takeover === "caps") return accent
    if (takeover === "charging") return green
    if (takeover === "unplugged") return orange
    if (takeover === "volume" || takeover === "brightness") return fg
    if (takeover === "workspace") return accent
    if (stRec) return urgent
    if (micOn) return orange
    if (camOn) return green
    if (playing) return accent
    return "transparent"
  }
  readonly property real glowStrength: takeover === "unplugged" ? 0.32
    : (takeover !== "" ? 0.55 : (glowColor.a > 0 ? 0.28 : 0))

  // ---- Geometry. A floating capsule that grows downward when it has news.
  // ---- Idle sprite at the compact pill's right edge. A GIF animates on
  //      its own the whole time it is visible — music playing or not — and
  //      a PNG strip follows frame 1 = rest, 2..N = the loop, stepped by
  //      the timer below while music plays. The sheet sits inset from the
  //      capsule's top and bottom edge (spriteGap) so a little of the
  //      pill's height stays empty over and under it. An unloadable custom
  //      sheet falls back to the bundled GIF.
  readonly property bool spriteOn: Settings.spriteEnabled(settings)
  readonly property int spriteFrames: Settings.spriteFrameCount(settings)
  readonly property string spriteDefaultSource: Qt.resolvedUrl("assets/zerotwo.gif").toString()
  readonly property string spriteRequestedSource: {
    var p = Settings.spriteSheetPath(settings)
    if (p === "") return ""
    if (p.indexOf("~/") === 0) return "file://" + homeDir + p.slice(1)
    if (p.indexOf("/") === 0) return "file://" + p
    if (/^[a-z][a-z0-9+.-]*:/i.test(p)) return p
    return Qt.resolvedUrl(p).toString()
  }
  property bool spriteBroken: false
  onSpriteRequestedSourceChanged: spriteBroken = false
  readonly property string spriteSource: (spriteRequestedSource !== "" && !spriteBroken)
    ? spriteRequestedSource : spriteDefaultSource
  readonly property bool spriteIsGif: /\.gif(\?.*)?$/i.test(spriteSource)
  readonly property int spriteEffFrames: spriteIsGif ? 1 : spriteFrames
  // The capsule is compactH tall; the sprite leaves spriteGap empty over
  // and under itself, so the sheet is drawn spriteH tall and its width
  // follows from that to keep the sheet's aspect (32 is compactH, declared
  // with the geometry below).
  readonly property real spriteGap: Settings.spriteGap(settings)
  readonly property real spriteH: Math.max(8, 32 - 2 * spriteGap)
  readonly property real spriteAspect: {
    var w = spriteIsGif ? spriteImage.sourceSize.width
      : spriteImage.sourceSize.width / Math.max(1, spriteFrames)
    var h = spriteImage.sourceSize.height
    return h > 0 ? w / h : 1
  }
  readonly property real spriteW: Math.max(16, Math.min(64, spriteH * spriteAspect))
  // The lyrics overlay gains a thumbnail slot on its left edge whenever the
  // player publishes artwork; the pill widens by the slot so the centred
  // text keeps its width and the sprite keeps the right edge.
  readonly property bool overlayThumbOn: !!(hasMedia && player && player.trackArtUrl)
  property int spriteFrame: 0
  onSpriteEffFramesChanged: if (spriteFrame >= spriteEffFrames) spriteFrame = 0
  Timer {
    id: spriteTimer
    interval: 170
    repeat: true
    running: root.spriteOn && root.playing && !root.tucked
      && (root.takeover === "" || root.takeover === "lyrics")
      && !root.expanded && !root.settingsMenuOpen && !root.trayMenuOpen && !root.launcherOpen
    onTriggered: {
      var count = root.spriteEffFrames
      if (count < 2) { root.spriteFrame = 0; return }
      var cur = root.spriteFrame
      root.spriteFrame = (cur < 1 || cur + 1 >= count) ? 1 : cur + 1
    }
  }
  readonly property real compactW: (hasMedia ? 222 : 132) + activeCount * 20 + (timerActive ? 48 : 0)
    + (spriteOn ? spriteW + 10 : 0)
  readonly property real compactH: 32
  readonly property real topGap: 4
  readonly property real maxCardW: 460
  readonly property real maxCardH: 246

  // ---- Auto-hide: tuck into the edge unless there is something to show.
  readonly property bool autoHide: !(settings && settings.autoHide === false)
  // A focused full-screen window (movie, presentation, game) owns the whole
  // screen, so the pill tucks away instead of floating over the content. The
  // sliver stays hoverable like any other tuck, so moving the pointer there
  // brings it back until the pointer leaves again.
  readonly property bool fullscreenActive: {
    // The foreign-toplevel manager tracks the active window even when
    // HyprlandToplevel.activated goes stale right after the shell starts.
    var active = ToplevelManager.activeToplevel
    if (active && active.fullscreen === true) return true
    // On a workspace switch, activeToplevel can briefly still refer to the
    // previous window. Check the newly focused workspace before rendering its
    // workspace takeover.
    var ws = Hyprland.focusedWorkspace
    var values = ws && ws.toplevels ? ws.toplevels.values : []
    for (var i = 0; i < values.length; i++) {
      var t = values[i]
      if (!t) continue
      var surface = t.wayland
      if (surface && surface.fullscreen === true) return true
    }
    return false
  }
  readonly property bool fullscreenTuck: !(settings && settings.tuckFullscreen === false)
  property bool fullscreenExitReveal: false
  Timer {
    id: fullscreenExitTimer
    interval: 3000
    onTriggered: root.fullscreenExitReveal = false
  }
  onFullscreenActiveChanged: {
    if (fullscreenActive) {
      workspaceToastTimer.stop()
      pendingWorkspaceToast = ""
      if (takeover === "workspace") endTakeover()
      fullscreenExitTimer.stop()
      fullscreenExitReveal = false
      applyLyricsTakeover()
    } else if (fullscreenTuck && pendingWorkspaceToast === ""
               && !workspaceToastTimer.running && takeover !== "workspace") {
      fullscreenExitReveal = true
      fullscreenExitTimer.restart()
      applyLyricsTakeover()
    } else {
      fullscreenExitTimer.stop()
      fullscreenExitReveal = false
      applyLyricsTakeover()
    }
  }
  readonly property real tuckedPeek: 3
  readonly property real hoverMargin: 24
  readonly property bool desktopEmpty: {
    var ws = Hyprland.focusedWorkspace
    return !(ws && ws.toplevels && ws.toplevels.values.length > 0)
  }
  readonly property bool panelOpen: {
    var list = Quickshell.windows ? Quickshell.windows.values : []
    for (var i = 0; i < list.length; i++) {
      var w = list[i]
      if (!w || w.open !== true) continue
      var owner = w.owner
      var id = owner ? String(owner.moduleName || "") : ""
      if (id === "") continue
      for (var j = 0; j < panelCatalog.length; j++)
        if (sameWidget(id, panelCatalog[j].id)) return true
      for (var k = 0; k < barWidgets.length; k++)
        if (sameWidget(id, barWidgets[k].id)) return true
    }
    return false
  }
  // A running (or paused mid-way) focus timer holds the pill up so its
  // countdown stays glanceable instead of tucking away. A focused full-screen
  // window overrides that and every takeover; hovering or opening a menu still
  // expands the pill as usual.
  readonly property bool tucked: !menuSwitching && !expanded && !panelOpen
    && ((fullscreenActive && fullscreenTuck)
        || (autoHide && !desktopEmpty && takeover === "" && !timerActive
          && !fullscreenExitReveal && !lyricsOverlayWaiting))
  function peekPop(ms) {
    peek = true
    peekTimer.interval = Math.max(1000, ms || 3000)
    peekTimer.restart()
  }
  onPlayingChanged: {
    if (playing && hasMedia && !lyricsOverlayWaiting) peekPop(3000)
    spriteFrame = (playing && spriteEffFrames >= 2) ? 1 : 0
    // A GIF keeps its own animation running with or without music, so it is
    // never snapped back to its first frame; a PNG strip's rest pose is the
    // spriteFrame reset above.
    if (!playing && !spriteIsGif) { spriteImage.currentFrame = 0; spriteOverlayImage.currentFrame = 0 }
  }

  // New screenshots: watch the directory instead of polling `ls` every 3s.
  readonly property string screenshotDir: {
    var env = Quickshell.env("OMARCHY_SCREENSHOT_DIR")
    return env !== undefined && env !== null && String(env) !== ""
      ? String(env) : Quickshell.env("HOME") + "/Pictures/Screenshots"
  }
  property string lastShot: ""
  readonly property string screenshotTakeoverSource: {
    if (takeover !== "screenshot" || lastShot === "") return ""
    return "file://" + encodeURI(screenshotDir + "/" + lastShot)
  }
  function openLastScreenshot() {
    if (lastShot === "") return
    Quickshell.execDetached(["xdg-open", screenshotDir + "/" + lastShot])
    endTakeover()
  }
  Process {
    id: shotProc
    command: ["sh", "-c", "ls -t1 \"$1\" 2>/dev/null | head -1", "sh", root.screenshotDir]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.noteShot(text.trim()) }
  }
  function noteShot(name) {
    if (name === "") { lastShot = ""; return }
    var first = lastShot === ""
    var changed = name !== lastShot
    lastShot = name
    if (first || !changed) return
    showTakeover("screenshot", "", strings.t("screenshot.title"), name, 0, 4000)
    if (takeover !== "screenshot") peekPop(4000)
  }
  FileView {
    path: root.screenshotDir + "/"
    watchChanges: true
    printErrors: false
    onFileChanged: if (!shotProc.running) shotProc.running = true
  }

  // ---- Focus timer: counts down in the Island itself and shows the
  //      remaining time on the compact pill while it runs. Session-only.
  property int timerDuration: 25 * 60
  property int timerFocusDuration: 25 * 60
  property int timerRemaining: 25 * 60
  property string timerMinutesText: "25"
  property bool timerRunning: false
  property double timerEndAt: 0
  property string timerPhase: "focus"
  property bool timerSilence: true
  property bool timerPomodoro: false
  // The DND state from before a focus run silenced notifications, or null
  // when no run has captured it (nothing to restore).
  property var timerResumeDnd: null
  // Scheduled shutdown: a transient systemd user timer runs
  // `omarchy-system shutdown` after the chosen span. Island keeps
  // the deadline for its countdown chip and cancels the same unit on tap.
  // Unlike the focus timer this may fire while the pill is tucked, since the
  // point is to walk away from the machine.
  property double shutdownEndAt: 0
  property int shutdownPreset: 0
  property string shutdownMinutesText: "30"
  property int shutdownRemaining: 0
  readonly property bool timerActive: timerRunning
    || (timerRemaining > 0 && timerRemaining < timerDuration)
  Timer {
    id: timerTick
    interval: 1000
    repeat: true
    running: root.timerRunning
    onTriggered: {
      var left = Math.max(0, Math.round((root.timerEndAt - Date.now()) / 1000))
      root.timerRemaining = left
      if (left <= 0) root.finishTimer()
    }
  }
  function timerFormat(sec) {
    var total = Math.max(0, Math.round(sec))
    var m = Math.floor(total / 60)
    var s = total % 60
    return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
  }
  function setDnd(on) {
    if (stDnd === on) return
    stDnd = on
    Quickshell.execDetached(["omarchy", "toggle", "notification", "silencing"])
  }
  function restoreTimerDnd() {
    if (timerSilence) endTimerSilence()
  }
  function endTimerSilence() {
    if (timerResumeDnd === false) setDnd(false)
    timerResumeDnd = null
  }
  function timerToggle() {
    if (timerRunning) {
      timerRemaining = Math.max(0, Math.round((timerEndAt - Date.now()) / 1000))
      timerRunning = false
      timerEndAt = 0
    } else {
      if (timerRemaining <= 0) {
        timerPhase = "focus"
        timerDuration = timerFocusDuration
        timerRemaining = timerDuration
      }
      var freshFocus = timerPhase === "focus" && timerRemaining >= timerDuration
      timerEndAt = Date.now() + timerRemaining * 1000
      timerRunning = true
      if (freshFocus && timerSilence) {
        timerResumeDnd = stDnd
        setDnd(true)
      }
    }
    saveIslandState()
  }
  function timerReset() {
    timerRunning = false
    timerPhase = "focus"
    timerDuration = timerFocusDuration
    timerRemaining = timerDuration
    timerEndAt = 0
    restoreTimerDnd()
    saveIslandState()
  }
  function timerSetDuration(sec) {
    if (timerRunning) return
    var minutes = SystemModel.durationMinutes(Math.round(Number(sec) / 60))
    if (minutes <= 0) return false
    timerFocusDuration = minutes * 60
    timerMinutesText = String(minutes)
    if (timerPhase === "focus") {
      timerDuration = timerFocusDuration
      timerRemaining = timerFocusDuration
    }
    saveIslandState()
    return true
  }
  function timerCommitMinutes(value) {
    var minutes = SystemModel.durationMinutes(value)
    if (minutes <= 0) {
      timerMinutesText = String(Math.round(timerFocusDuration / 60))
      return false
    }
    timerMinutesText = String(minutes)
    if (minutes * 60 !== timerFocusDuration) timerSetDuration(minutes * 60)
    return true
  }
  function finishTimer() {
    timerRunning = false
    var finishedDuration = timerDuration
    var finishedPhase = timerPhase
    timerRemaining = 0
    timerEndAt = 0
    if (finishedPhase === "focus") {
      restoreTimerDnd()
      if (timerPomodoro) {
        timerPhase = "break"
        timerDuration = 5 * 60
        timerRemaining = timerDuration
        timerEndAt = Date.now() + timerRemaining * 1000
        timerRunning = true
        saveIslandState()
        showTakeover("timer", "", strings.t("timer.break"), timerFormat(timerDuration), 0, 6000)
        if (takeover !== "timer") peekPop(3000)
        return
      }
    } else {
      timerPhase = "focus"
      timerDuration = timerFocusDuration
    }
    saveIslandState()
    showTakeover("timer", "", strings.t("timer.done"), timerFormat(finishedDuration), 0, 6000)
    if (takeover !== "timer") peekPop(3000)
  }
  function shutdownScheduleScript(minutes) {
    var mins = SystemModel.durationMinutes(minutes)
    if (mins <= 0) return ""
    // Stop any stale unit first so a new schedule replaces an armed one.
    return "systemctl --user stop oma-island-shutdown.timer oma-island-shutdown.service 2>/dev/null; "
      + "systemd-run --user --quiet --collect --unit=oma-island-shutdown "
      + "--description='OmaIsland scheduled shutdown' "
      + "--timer-property=AccuracySec=1s --on-active=" + mins + "min "
      + "omarchy-system shutdown"
  }
  function shutdownCancelScript() {
    return "systemctl --user stop oma-island-shutdown.timer oma-island-shutdown.service 2>/dev/null; "
      + "systemctl --user reset-failed oma-island-shutdown.timer oma-island-shutdown.service 2>/dev/null; exit 0"
  }
  function toggleShutdown(minutes) {
    var mins = SystemModel.durationMinutes(minutes)
    if (mins <= 0 || shutdownProc.running) return
    if (root.shutdownEndAt > 0 && root.shutdownPreset === mins) {
      shutdownProc.cancelling = true
      shutdownProc.command = ["sh", "-c", root.shutdownCancelScript()]
      shutdownProc.running = true
      return
    }
    shutdownProc.cancelling = false
    shutdownProc.minutes = mins
    shutdownProc.command = ["sh", "-c", root.shutdownScheduleScript(mins)]
    shutdownProc.running = true
  }
  function applyShutdownMinutes(value) {
    var minutes = SystemModel.durationMinutes(value)
    if (minutes <= 0) {
      shutdownMinutesText = String(shutdownPreset || 30)
      return false
    }
    shutdownMinutesText = String(minutes)
    toggleShutdown(minutes)
    return true
  }
  Process {
    id: shutdownProc
    property int minutes: 0
    property bool cancelling: false
    onExited: function(code) {
      if (code !== 0) {
        // A failed reschedule has already stopped any earlier unit, so do not
        // keep showing a deadline that systemd no longer holds.
        if (!shutdownProc.cancelling && root.shutdownEndAt > 0) {
          root.shutdownEndAt = 0
          root.shutdownPreset = 0
          root.shutdownRemaining = 0
          root.saveIslandState()
        }
        return
      }
      if (shutdownProc.cancelling) {
        root.shutdownEndAt = 0
        root.shutdownPreset = 0
        root.shutdownRemaining = 0
      } else {
        root.shutdownEndAt = Date.now() + shutdownProc.minutes * 60000
        root.shutdownPreset = shutdownProc.minutes
        root.shutdownMinutesText = String(shutdownProc.minutes)
        root.shutdownRemaining = shutdownProc.minutes * 60
      }
      root.saveIslandState()
    }
  }
  Timer {
    id: shutdownSyncTimer
    interval: 1000
    repeat: true
    triggeredOnStart: true
    running: root.settingsMenuOpen && root.settingsFocus === "timer" && root.shutdownEndAt > 0
    onTriggered: {
      var left = SystemModel.secondsUntil(root.shutdownEndAt, Date.now())
      root.shutdownRemaining = left
      if (left <= 0) {
        root.shutdownEndAt = 0
        root.shutdownPreset = 0
        root.saveIslandState()
      }
    }
  }

  // ---- Peek Desktop: sweep every window of the active workspace onto a
  //      scratch special workspace (tagged with where it came from) so
  //      the desktop shows through; toggling again puts them all back.
  //      Pinned windows stay put.
  readonly property string peekTagPrefix: "island-peek-"
  readonly property string peekDesktopScript: [
    "clients=$(hyprctl clients -j)",
    "tagged=$(echo \"$clients\" | jq -r '.[] | select(.tags[]? | test(\"^" + root.peekTagPrefix + "[0-9]+$\")) | .address' | head -1)",
    "if [ -n \"$tagged\" ]; then",
    "  echo \"$clients\" | jq -r '.[] | select(.tags[]? | test(\"^" + root.peekTagPrefix + "[0-9]+$\")) | [.address, (.tags[] | select(test(\"^" + root.peekTagPrefix + "[0-9]+$\")))] | @tsv' | while IFS=$'\\t' read -r addr tag; do",
    "    ws=${tag#" + root.peekTagPrefix + "}",
    "    hyprctl dispatch \"hl.dsp.window.tag({ tag = \\\"-" + "$tag" + "\\\", window = \\\"address:$addr\\\" })\" >/dev/null",
    "    hyprctl dispatch \"hl.dsp.window.move({ workspace = \\\"$ws\\\", follow = false, window = \\\"address:$addr\\\" })\" >/dev/null",
    "  done",
    "else",
    "  ws=$(hyprctl activeworkspace -j | jq .id)",
    "  [[ $ws =~ ^[0-9]+$ ]] || exit 0",
    "  echo \"$clients\" | jq -r --argjson ws \"$ws\" '.[] | select(.mapped == true and .pinned == false and .workspace.id == $ws) | .address' | while read -r addr; do",
    "    hyprctl dispatch \"hl.dsp.window.tag({ tag = \\\"+" + root.peekTagPrefix + "$ws\\\", window = \\\"address:$addr\\\" })\" >/dev/null",
    "    hyprctl dispatch \"hl.dsp.window.move({ workspace = \\\"special:peek\\\", follow = false, window = \\\"address:$addr\\\" })\" >/dev/null",
    "  done",
    "fi"
  ].join("\n")
  Process {
    id: peekDesktopProc
    command: ["bash", "-lc", root.peekDesktopScript]
  }
  function togglePeekDesktop() {
    if (!peekDesktopProc.running) peekDesktopProc.running = true
  }

  readonly property real targetW: {
    if (menuSwitching) return compactW
    if (fullscreenActive && fullscreenTuck && !expanded) return compactW
    if (launcherOpen) return launcherWidth
    if (trayMenuOpen) return maxCardW
    if (takeover === "notif" || takeover === "screenshot") return 380
    if (takeover === "lyrics") return (spriteOn ? 380 + spriteW + 10 : 380) + (overlayThumbOn ? 54 : 0)
    if (takeover === "timer") return 300
    if (takeover === "volume" || takeover === "brightness") return 260
    if (takeover === "charging" || takeover === "unplugged") return 284
    if (takeover === "workspace") return 130
    if (takeover === "caps") return 200
    if (expanded) return maxCardW
    return compactW
  }
  readonly property real targetH: {
    if (menuSwitching) return compactH
    if (fullscreenActive && fullscreenTuck && !expanded) return compactH
    if (launcherOpen) return launcherHeight
    if (trayMenuOpen) {
      if (trayWindowMoveOpen) return 118
      var rows = trayMenuRows
      var content = 0
      for (var i = 0; i < rows.length; i++) content += rows[i].isSeparator ? 9 : 28
      return Math.max(132, Math.min(maxCardH, 62 + content + 4))
    }
    if (takeover === "notif" || takeover === "screenshot") return 64
    if (takeover === "lyrics") return Math.max(56, lyricOverlayLines.implicitHeight + 20)
    if (takeover === "timer") return 52
    if (takeover === "volume" || takeover === "brightness") return 48
    if (takeover === "charging" || takeover === "unplugged") return 58
    if (takeover === "workspace" || takeover === "caps") return 44
    if (settingsMenuOpen) {
      if (settingsFocus === "battery" && root.accessoryCount > 0) return maxCardH + 20
      if (settingsFocus === "timer") return maxCardH + 48
      if (settingsFocus === "overlay")
        return Math.max(maxCardH + 60, 54 + overlayColumn.implicitHeight + 16)
      if (settingsFocus === "displays") {
        // Header + pill-screen chips + one row per monitor, each 30 tall.
        var displayRows = Math.max(1, monitorCount)
        return Math.max(maxCardH, 131 + 34 * displayRows)
      }
      if (settingsFocus === "wifi" && root.wifiMenuExtra > 0) {
        var wifiCount = root.wifiNetworkRows.length
        var wifiListH = wifiCount > 0 ? Math.min(wifiCount * 27 - 2, maxCardH - 54 - 16 - 8) : 0
        return Math.max(maxCardH, 54 + 18 + root.wifiMenuExtra + wifiListH + 6)
      }
      return maxCardH
    }
    if (expanded) return page === 0 ? (hasMedia ? 188 : 140)
      : (page === 1 ? ((root.source !== null ? 168 : 140) + (root.trayRowVisible ? 36 : 0) + root.barWidgetRowHeight + root.audioSinkListHeight + root.audioSourceListHeight + root.audioStreamListHeight)
      : (page === 2 ? 184 + root.drivesShift : maxCardH))
    return compactH
  }

  QsMenuOpener { id: trayMenuOpener; menu: root.trayMenuOwner ? root.trayMenuOwner.menu : null }

  // A tray icon, recolouring symbolic art with the island foreground.
  component TrayGlyph: Item {
    id: trayGlyph
    required property var icon
    readonly property bool symbolic: root.trayIconSymbolic(icon)
    Image {
      id: trayGlyphImage
      anchors.fill: parent
      fillMode: Image.PreserveAspectFit
      sourceSize.width: 28
      sourceSize.height: 28
      source: String(trayGlyph.icon || "")
      visible: !trayGlyph.symbolic
      layer.enabled: trayGlyph.symbolic
    }
    Rectangle {
      anchors.fill: trayGlyphImage
      color: root.fg
      visible: trayGlyph.symbolic
      layer.enabled: trayGlyph.symbolic
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: trayGlyphImage
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }
    }
  }

  // ---- Shared UI primitives. Inline components keep the card markup small
  //      without changing how it looks or behaves.
  component T: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: root.dim
    font.pixelSize: 12
  }
  component G: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    color: root.fg
    font.pixelSize: 13
  }
  component IconBtn: Rectangle {
    id: btn
    property string glyph: ""
    property string tip: ""
    property color ink: root.fg
    property int box: 24
    signal hit()
    width: box; height: box; radius: box / 2
    color: area.containsMouse || area.pressed ? root.chip : "transparent"
    G { anchors.centerIn: parent; text: btn.glyph; color: btn.ink; font.pixelSize: Math.round(btn.box * 0.55) }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (btn.tip) root.showTip(btn.tip, btn)
      onExited: if (btn.tip) root.hideTip(btn)
      onClicked: btn.hit()
    }
  }
  component RoundChip: Rectangle {
    id: chipItem
    property string glyph: ""
    property string tip: ""
    property color ink: root.fg
    property bool active: false
    property color activeFill: root.chip
    property int box: 24
    property int glyphSize: Math.round(box * 0.55)
    signal hit()
    width: box; height: box; radius: box / 2
    color: active ? activeFill : (area.containsMouse ? root.chip : "transparent")
    scale: area.pressed ? 0.92 : 1
    Behavior on scale { NumberAnimation { duration: Style.duration(80) } }
    G { anchors.centerIn: parent; text: chipItem.glyph; color: chipItem.ink; font.pixelSize: chipItem.glyphSize }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (chipItem.tip) root.showTip(chipItem.tip, chipItem)
      onExited: if (chipItem.tip) root.hideTip(chipItem)
      onClicked: chipItem.hit()
    }
  }
  component SliderRow: Item {
    id: sliderRow
    property string glyph: ""
    property string label: ""
    property real value: 0
    property string readout: ""
    property bool dimmed: false
    property string tip: ""
    property bool chevron: false
    property string panelId: ""
    property bool live: true
    property real stepSize: 0.05
    property real minimum: 0
    property real maximum: 1
    property bool integer: false
    signal moved(real v)
    signal released(real v)
    signal mute()
    width: parent ? parent.width : 0
    height: 30
    // Hovering the row (anywhere on it) and scrolling nudges the slider.
    // The track itself has its own wheel handling in Ui.PanelSlider.
    function nudge(dir) {
      var s = panelSlider
      var next = Math.max(s.minimum, Math.min(s.maximum, s.liveValue + dir * s.step))
      if (s.integer) next = Math.round(next)
      s.liveValue = next
      if (sliderRow.live) sliderRow.moved(next)
      else sliderRow.released(next)
    }
    G {
      x: 0; width: 22
      anchors.verticalCenter: parent.verticalCenter
      text: sliderRow.glyph
      color: sliderRow.dimmed ? root.dim : root.fg
      font.pixelSize: 15
      MouseArea { anchors.fill: parent; onClicked: sliderRow.mute() }
    }
    T { x: 30; width: 108; anchors.verticalCenter: parent.verticalCenter; text: sliderRow.label; elide: Text.ElideRight; color: root.fg }
    Ui.PanelSlider {
      id: panelSlider
      x: 152; width: sliderRow.width - 220
      anchors.verticalCenter: parent.verticalCenter
      value: Math.max(0, sliderRow.value)
      minimum: sliderRow.minimum
      maximum: sliderRow.maximum
      step: sliderRow.stepSize
      integer: sliderRow.integer
      fillColor: root.fg; knobColor: root.fg; trackColor: root.chip
      onMoved: function(v) { if (sliderRow.live) sliderRow.moved(v) }
      onReleased: function(v) { if (!sliderRow.live) sliderRow.released(v) }
      onRightClicked: sliderRow.mute()
    }
    T {
      width: 40; horizontalAlignment: Text.AlignRight
      anchors { right: parent.right; rightMargin: 30; verticalCenter: parent.verticalCenter }
      text: sliderRow.readout
      color: sliderRow.dimmed ? root.dim : root.fg
    }
    IconBtn {
      visible: sliderRow.chevron
      box: 24
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      glyph: "󰅂"
      tip: sliderRow.tip
      onHit: root.openPanel(sliderRow.panelId)
    }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      orientation: Qt.Vertical
      onWheel: function(event) {
        var dy = event.angleDelta.y
        if (dy === 0) return
        event.accepted = true
        sliderRow.nudge(dy > 0 ? 1 : -1)
      }
    }
  }
  component MenuRow: Rectangle {
    id: menuRow
    required property var rowData
    property string glyph: ""
    property string name: ""
    property string detail: ""
    property bool connected: false
    property bool showMenu: true
    signal activated()
    signal menu()
    width: parent ? parent.width : 0
    height: 25
    radius: 6
    color: rowMouse.containsMouse ? root.chip
      : (menuRow.connected ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.06) : "transparent")
    G { x: 6; width: 18; anchors.verticalCenter: parent.verticalCenter; text: menuRow.glyph; color: menuRow.connected ? root.fg : root.dim }
    T {
      x: 30; width: menuRow.width - 128
      anchors.verticalCenter: parent.verticalCenter
      text: menuRow.name; elide: Text.ElideRight
      color: menuRow.connected ? root.fg : root.dim
      font.pixelSize: 11
    }
    T {
      anchors { right: parent.right; rightMargin: menuRow.showMenu ? 28 : 14; verticalCenter: parent.verticalCenter }
      text: menuRow.detail
      font.pixelSize: 9
    }
    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onClicked: function(mouse) { if (mouse.button === Qt.RightButton) menuRow.menu(); else menuRow.activated() }
    }
    IconBtn {
      visible: menuRow.showMenu
      box: 20
      anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
      glyph: "⋯"
      ink: root.dim
      onHit: menuRow.menu()
    }
  }
  // Menu lists scroll with the wheel when they overflow. The handler is
  // disabled for a list that fits, so the wheel falls through to menu
  // navigation instead of being swallowed by a list that cannot move.
  component ListFlickable: Flickable {
    id: listFlick
    contentWidth: width
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    interactive: contentHeight > height
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      orientation: Qt.Vertical
      enabled: listFlick.contentHeight > listFlick.height
        && !root.settingsContextOpen && !root.wifiPromptOpen
      onWheel: function(event) {
        var step = event.pixelDelta && event.pixelDelta.y !== 0
          ? event.pixelDelta.y : event.angleDelta.y * 0.5
        if (step === 0) return
        event.accepted = true
        var maxY = Math.max(0, listFlick.contentHeight - listFlick.height)
        var nextY = Math.max(0, Math.min(maxY, listFlick.contentY - step))
        if (nextY === listFlick.contentY) return
        if (listFlick.moving) listFlick.cancelFlick()
        listFlick.contentY = nextY
      }
    }
  }
  // Picture-in-picture overlay: ScreencopyView mirrors the player's whole
  // window live into a small always-on-top box, so a playing video stays
  // visible while working in other windows. The hover controls switch
  // the box between Move mode (dragging repositions it) and Frame mode
  // (dragging selects the exact region to show instead; right-drag or
  // Alt-drag frames in either mode) — for a browser window, just the
  // video area. Clicking the box toggles playback; the corner buttons
  // focus the real window or dismiss it.
  //
  // The box mirrors whatever texture the compositor holds for the source
  // window. A player that stops presenting while its window sits on
  // another workspace — Qt players such as Media Viewer do — therefore
  // stays frozen on its last frame there; that pause is in the app, not
  // the capture. Players that keep presenting while hidden (mpv,
  // browsers) stream into the box from any workspace.
  component PipWindow: PanelWindow {
    id: pipShell
    property bool active: false
    property var sourceToplevel: null
    property bool isMedia: false
    property string placeholderArt: ""
    property string placeholderText: ""
    property string focusTip: "Show window"
    property real defaultOffsetX: 16
    property real defaultOffsetY: 56
    signal closeRequested()
    signal activateRequested()
    signal toggleMediaRequested()
    signal previousMediaRequested()
    signal nextMediaRequested()

    // The region of the window shown in the box, as fractions of
    // the window. It starts as the whole window; right-dragging (or
    // Alt-dragging) on the box selects the exact region to show instead.
    // Switching to another source window drops the manual selection.
    // What a plain left-drag on the box does: "move" repositions the box,
    // "frame" selects the region to show. Switched by the corner buttons,
    // so trackpads never need right-drag or Alt chords. Right-drag and
    // Alt-drag always frame, in either mode.
    property string pipMode: "move"
    // Resizing the captured window kills its toplevel-export session: the
    // view stops and falls back to the placeholder. Cycling the capture
    // source through null renegotiates the session at the new size. One
    // layout change can kill several sessions in a row (a cover window
    // opening, then closing, resizes the source twice), and a stop that
    // lands while the box is inactive must not be the last retry — so a
    // watchdog keeps cycling the capture until frames arrive again,
    // instead of trusting a single restart attempt to stick.
    property bool pipCapturing: true
    property bool pipRestartPending: false
    Timer {
      id: recaptureTimer
      interval: 150
      repeat: false
      onTriggered: {
        pipShell.pipRestartPending = false
        if (!pipShell.sourceToplevel) {
          // The box hid while this restart was queued; capturing now would
          // only warn about a missing source. A new source re-arms the
          // capture through onSourceToplevelChanged.
          return
        }
        pipShell.pipCapturing = true
        try { pipView.captureFrame() } catch (e) {}
      }
    }
    function restartPipCapture() {
      if (!pipShell.active || pipShell.pipRestartPending) return
      pipShell.pipRestartPending = true
      pipShell.pipCapturing = false
      recaptureTimer.restart()
    }
    Timer {
      id: pipWatchdog
      interval: 800
      repeat: true
      running: pipShell.active && !pipView.hasContent && !pipShell.pipRestartPending
      onTriggered: pipShell.restartPipCapture()
    }
    onActiveChanged: if (active) restartPipCapture()
    property bool pipManual: false
    property real manX: 0
    property real manY: 0
    property real manW: 1
    property real manH: 1
    readonly property var pipCrop: pipShell.pipManual
      ? ({ x: pipShell.manX, y: pipShell.manY, w: pipShell.manW, h: pipShell.manH })
      : ({ x: 0, y: 0, w: 1, h: 1 })
    onSourceToplevelChanged: {
      pipShell.pipManual = false
      if (pipShell.active) pipShell.restartPipCapture()
    }
    readonly property bool pipCropped: pipCrop.x > 0.001 || pipCrop.y > 0.001
      || pipCrop.w < 0.999 || pipCrop.h < 0.999
    readonly property real pipAsp: pipView.sourceSize.width > 0
      ? (pipShell.pipCrop.w * pipView.sourceSize.width)
        / Math.max(1, pipShell.pipCrop.h * pipView.sourceSize.height)
      : 16 / 9
    property real userW: 0
    readonly property real pipW: {
      var asp = pipShell.pipAsp
      var w = pipShell.userW > 0 ? pipShell.userW : Math.min(420, 320 * asp)
      w = Math.max(180, Math.min(800, w))
      if (w / asp > 560) w = 560 * asp
      return w
    }
    readonly property real pipH: pipShell.pipW / pipShell.pipAsp
    // Free placement: -1 keeps the default bottom-right corner; dragging
    // the box sets an explicit position on its screen.
    property real posX: -1
    property real posY: -1
    // The box lives on the screen showing its source window, so a video
    // playing on the second display keeps its PiP there instead of
    // floating over the primary one. A window on no screen yet (starting
    // up, or reporting geometry late) falls back to the island's screen.
    readonly property var targetScreen: {
      var list = sourceToplevel && sourceToplevel.screens ? sourceToplevel.screens : []
      for (var i = 0; i < list.length; i++)
        if (ScreenModel.isReal(list[i])) return list[i]
      return root.islandScreen
    }
    screen: pipShell.targetScreen
    readonly property real screenW: pipShell.screen && pipShell.screen.width > 0 ? pipShell.screen.width : 1366
    readonly property real screenH: pipShell.screen && pipShell.screen.height > 0 ? pipShell.screen.height : 768
    // A dragged position is clamped into whichever screen the box is on
    // now, so a window moving to a smaller display cannot strand it off
    // the edge.
    readonly property real effX: pipShell.posX >= 0
      ? Math.max(0, Math.min(pipShell.posX, pipShell.screenW - pipShell.pipW))
      : Math.max(0, pipShell.screenW - pipShell.pipW - pipShell.defaultOffsetX)
    readonly property real effY: pipShell.posY >= 0
      ? Math.max(0, Math.min(pipShell.posY, pipShell.screenH - pipShell.pipH))
      : Math.max(0, pipShell.screenH - pipShell.pipH - pipShell.defaultOffsetY)
    anchors { top: true; left: true }
    margins { left: pipShell.effX; top: pipShell.effY }
    implicitWidth: pipShell.pipW
    implicitHeight: pipShell.pipH
    visible: pipShell.active
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Overlay, not Top: a fullscreen window covers the Top layer, which
    // would hide the box exactly while the user is watching video or has
    // another app fullscreen — the moments PiP is wanted.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: pipBox }

    Rectangle {
      id: pipBox
      anchors.fill: parent
      radius: 12
      color: "#000000"
      clip: true
      border.width: 1
      border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.18)

      // Hover tracked at the box level, not via pipMouse.containsMouse:
      // the corner buttons' own MouseAreas would steal the hover from the
      // box's MouseArea underneath them and make the controls flicker.
      HoverHandler {
        id: pipHover
        Component.onCompleted: parent = pipShell.contentItem
      }

      ScreencopyView {
        id: pipView
        x: -pipShell.pipCrop.x * width
        y: -pipShell.pipCrop.y * height
        width: pipBox.width / pipShell.pipCrop.w
        height: pipBox.height / pipShell.pipCrop.h
        live: pipShell.active
        paintCursor: false
        captureSource: pipShell.pipCapturing ? pipShell.sourceToplevel : null
        constraintSize: pipShell.pipCropped ? Qt.size(1280, 1280) : Qt.size(640, 640)
        onStopped: pipShell.restartPipCapture()
        onHasContentChanged: if (!hasContent) pipShell.restartPipCapture()
      }
      // Placeholder until the window produces frames (for example
      // while it sits on another workspace): the track art keeps the box
      // meaningful, with the title when there is no art.
      Item {
        anchors.fill: parent
        visible: !pipView.hasContent
        Image {
          id: pipArt
          anchors.fill: parent
          source: pipShell.placeholderArt
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          visible: status === Image.Ready
        }
        T {
          anchors.centerIn: parent
          width: parent.width - 32
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          visible: !pipArt.visible
          text: pipShell.placeholderText
          color: root.fg
          font.pixelSize: 12
        }
      }
      Rectangle {
        id: pipSel
        visible: pipMouse.framing
        x: Math.min(pipMouse.pressX, pipMouse.mouseX)
        y: Math.min(pipMouse.pressY, pipMouse.mouseY)
        width: Math.abs(pipMouse.mouseX - pipMouse.pressX)
        height: Math.abs(pipMouse.mouseY - pipMouse.pressY)
        color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.18)
        border.width: 1.5
        border.color: root.accent
      }
      MouseArea {
        id: pipMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property real pressX: 0
        property real pressY: 0
        property real startX: 0
        property real startY: 0
        property real baseX: 0
        property real baseY: 0
        property real baseW: 1
        property real baseH: 1
        property int pressButton: Qt.NoButton
        property bool moving: false
        property bool framing: false
        property bool frameArmed: false
        cursorShape: framing ? Qt.CrossCursor
          : (moving ? Qt.SizeAllCursor
          : (pipShell.pipMode === "frame" ? Qt.CrossCursor : Qt.PointingHandCursor))
        onPressed: function(mouse) {
          pressX = mouse.x; pressY = mouse.y
          pressButton = mouse.button
          startX = pipShell.effX; startY = pipShell.effY
          var c = pipShell.pipCrop
          baseX = c.x; baseY = c.y; baseW = c.w; baseH = c.h
          frameArmed = mouse.button === Qt.RightButton
            || (mouse.button === Qt.LeftButton
              && ((mouse.modifiers & Qt.AltModifier) !== 0 || pipShell.pipMode === "frame"))
          framing = false
          moving = false
        }
        onPositionChanged: function(mouse) {
          if (!pressed) return
          if (frameArmed) {
            if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 6)
              framing = true
            return
          }
          if (!moving && pressButton === Qt.LeftButton
              && Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 6)
            moving = true
          if (!moving) return
          pipShell.posX = Math.max(0, Math.min(Math.max(0, pipShell.screenW - pipShell.pipW),
            startX + mouse.x - pressX))
          pipShell.posY = Math.max(0, Math.min(Math.max(0, pipShell.screenH - pipShell.pipH),
            startY + mouse.y - pressY))
        }
        onReleased: function(mouse) {
          if (framing) {
            var x0 = Math.max(0, Math.min(width, Math.min(pressX, mouse.x)))
            var x1 = Math.max(0, Math.min(width, Math.max(pressX, mouse.x)))
            var y0 = Math.max(0, Math.min(height, Math.min(pressY, mouse.y)))
            var y1 = Math.max(0, Math.min(height, Math.max(pressY, mouse.y)))
            if (x1 - x0 > 24 && y1 - y0 > 24) {
              pipShell.manX = baseX + (x0 / width) * baseW
              pipShell.manY = baseY + (y0 / height) * baseH
              pipShell.manW = Math.max(0.04, ((x1 - x0) / width) * baseW)
              pipShell.manH = Math.max(0.04, ((y1 - y0) / height) * baseH)
              pipShell.pipManual = true
            }
          } else if (!moving && pressButton === Qt.LeftButton) {
            if (pipShell.isMedia) pipShell.toggleMediaRequested()
            else pipShell.activateRequested()
          }
          framing = false
          moving = false
          frameArmed = false
        }
        onCanceled: {
          framing = false
          moving = false
          frameArmed = false
        }
      }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        orientation: Qt.Vertical
        onWheel: function(event) {
          var dy = event.angleDelta.y
          if (dy === 0) return
          event.accepted = true
          var base = pipShell.userW > 0 ? pipShell.userW : pipShell.pipW
          pipShell.userW = Math.max(180, Math.min(800, base + dy * 0.25))
        }
      }
      Row {
        visible: pipShell.isMedia && root.player && root.player.canControl
          && (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
        anchors.centerIn: parent
        spacing: 8
        IconBtn {
          box: 36
          glyph: "󰒮"
          ink: "#ffffff"
          tip: "Previous"
          onHit: pipShell.previousMediaRequested()
        }
        IconBtn {
          box: 44
          glyph: root.playing ? "󰏤" : "󰐊"
          ink: "#ffffff"
          tip: root.playing ? "Pause" : "Play"
          onHit: pipShell.toggleMediaRequested()
        }
        IconBtn {
          box: 36
          glyph: "󰒭"
          ink: "#ffffff"
          tip: "Next"
          onHit: pipShell.nextMediaRequested()
        }
      }
      Rectangle {
        visible: (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
        anchors { left: parent.left; bottom: parent.bottom; margins: 8 }
        width: pipHint.implicitWidth + 16; height: 22; radius: 6
        color: Qt.rgba(0, 0, 0, 0.55)
        T {
          id: pipHint
          anchors.centerIn: parent
          text: pipShell.pipMode === "frame"
            ? (pipShell.isMedia ? "Drag to frame the video" : "Drag to frame region")
            : "Drag to move the box"
          color: "#ffffff"
          font.pixelSize: 10
        }
      }
      Row {
        visible: (pipHover.hovered || pipMouse.containsMouse) && !pipMouse.moving && !pipMouse.framing
        anchors { top: parent.top; right: parent.right; margins: 8 }
        spacing: 8
        RoundChip {
          box: 28
          glyph: "󰆾"
          tip: "Move mode: drag the box"
          active: pipShell.pipMode === "move"
          activeFill: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
          ink: pipShell.pipMode === "move" ? root.accent : "#ffffff"
          onHit: pipShell.pipMode = "move"
        }
        RoundChip {
          box: 28
          glyph: "󰆞"
          tip: "Frame mode: drag to select a region"
          active: pipShell.pipMode === "frame"
          activeFill: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35)
          ink: pipShell.pipMode === "frame" ? root.accent : "#ffffff"
          onHit: pipShell.pipMode = "frame"
        }
        IconBtn {
          visible: pipShell.pipManual
          box: 28
          glyph: "󰊔"
          ink: "#ffffff"
          tip: "Show whole window"
          onHit: pipShell.pipManual = false
        }
        IconBtn {
          box: 28
          glyph: "󰊓"
          ink: "#ffffff"
          tip: pipShell.focusTip
          onHit: pipShell.activateRequested()
        }
        IconBtn {
          box: 28
          glyph: "󰅖"
          ink: "#ffffff"
          tip: "Close picture-in-picture"
          onHit: pipShell.closeRequested()
        }
      }
      // Resize grip in the top-left corner; the bottom-right corner stays
      // fixed while dragging. Scrolling on the box also sets the width;
      // height follows the video aspect. Double-clicking resets the size
      // and position to the automatic bottom-right default.
      Item {
        visible: !pipMouse.moving && !pipMouse.framing && (pipHover.hovered || pipMouse.containsMouse || pipResize.containsMouse)
        x: 7; y: 7; width: 16; height: 16
        opacity: 0.85
        Rectangle { x: 0; y: 0; width: 14; height: 2; color: "#ffffff" }
        Rectangle { x: 0; y: 0; width: 2; height: 14; color: "#ffffff" }
        Rectangle { x: 5; y: 5; width: 9; height: 2; color: "#ffffff" }
        Rectangle { x: 5; y: 5; width: 2; height: 9; color: "#ffffff" }
      }
      MouseArea {
        id: pipResize
        x: 0; y: 0; width: 30; height: 30
        hoverEnabled: true
        cursorShape: Qt.SizeBDiagCursor
        property real dragX: 0
        property real dragW: 0
        property real dragRight: 0
        property real dragBottom: 0
        onPressed: function(mouse) {
          dragX = mouse.x
          dragW = pipShell.userW > 0 ? pipShell.userW : pipShell.pipW
          dragRight = pipShell.effX + pipShell.pipW
          dragBottom = pipShell.effY + pipShell.pipH
          pipShell.posX = pipShell.effX
          pipShell.posY = pipShell.effY
        }
        onPositionChanged: function(mouse) {
          if (!pressed) return
          var w = Math.max(180, Math.min(800, dragW + (dragX - mouse.x)))
          if (w / pipShell.pipAsp > 560) w = 560 * pipShell.pipAsp
          pipShell.userW = w
          pipShell.posX = Math.max(0, dragRight - w)
          pipShell.posY = Math.max(0, dragBottom - w / pipShell.pipAsp)
        }
        onDoubleClicked: {
          pipShell.userW = 0
          pipShell.posX = -1
          pipShell.posY = -1
        }
      }
    }
  }
  PipWindow {
    id: pipWin
    active: root.pipWindowOn
    sourceToplevel: root.pipToplevel
    isMedia: true
    placeholderArt: root.hasMedia ? (root.player.trackArtUrl || "") : ""
    placeholderText: root.hasMedia ? root.player.trackTitle : ""
    focusTip: "Show player window"
    WlrLayershell.namespace: "maestro-island-pip"
    onToggleMediaRequested: if (root.player) root.player.togglePlaying()
    onPreviousMediaRequested: if (root.player) root.player.previous()
    onNextMediaRequested: if (root.player) root.player.next()
    onActivateRequested: if (root.pipToplevel) root.pipToplevel.activate()
    onCloseRequested: root.pipOn = false
  }
  Variants {
    model: root.appPipAddresses
    delegate: Component {
      PipWindow {
        required property var modelData
        readonly property string winAddr: String(modelData || "")
        readonly property int slotIndex: Math.max(0, root.appPipAddresses.indexOf(winAddr))
        readonly property var targetToplevel: root.findPipToplevelByAddress(winAddr)
        active: targetToplevel !== null
        sourceToplevel: targetToplevel
        isMedia: false
        placeholderText: targetToplevel ? String(targetToplevel.title || "") : ""
        focusTip: "Focus window"
        defaultOffsetX: 16 + (slotIndex * 28)
        defaultOffsetY: (root.pipWindowOn ? 270 : 56) + (slotIndex * 28)
        WlrLayershell.namespace: "maestro-island-app-pip-" + winAddr
        onActivateRequested: if (targetToplevel) targetToplevel.activate()
        onCloseRequested: root.closeAppPip(winAddr)
      }
    }
  }
  component SeasonalOverlayWindow: PanelWindow {
    id: seasonalWindow
    property var overlayScreen: null
    // Rebuilt only when the particle list changes, so unrelated slider edits
    // (count, speed, size, opacity) do not reload the image loaders.
    readonly property string sourceKey: root.overlayItemsKey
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
      var items = root.overlayConfig.items
      var out = []
      for (var i = 0; i < items.length; i++) {
        var item = String(items[i] || "")
        var image = OverlayModel.isImageItem(item)
        var gif = image && OverlayModel.isGifItem(item)
        out.push({
          image: image,
          gif: gif,
          source: image ? root.resolveOverlaySource(item) : ""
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
    property var particles: []
    property int frameTick: 0
    property int loaderRevision: 0
    // Particle indices that need a Text or ShaderEffectSource delegate. They
    // are updated imperatively and only reassigned when membership changes, so
    // the Repeaters are not rebuilt every animation frame.
    property var glyphIndices: []
    property var gifIndices: []
    readonly property var canvasItem: overlayCanvasLoader.item
    // Recompute image boxes only when the image, its real pixel size or the
    // item size changes, not on every animation frame.
    readonly property var itemBoxes: {
      var revision = loaderRevision
      var size = root.overlaySize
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
    visible: root.overlayEnabled
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "omaisland-seasonal-overlay"
    mask: Region {}

    function syncImageSources() {
      var next = OverlayModel.uniqueImages(root.overlayConfig.items)
        .map(function(item) { return root.resolveOverlaySource(item) })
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
    function resetParticles() {
      particles = OverlayModel.spawn(width, height, root.overlayCount, root.overlayConfig.items)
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
      if (!meta || !meta.image) return root.overlaySize * 0.75 + 5
      var box = itemBoxes[particle.itemIndex]
      if (!box) return root.overlaySize * 0.75 + 5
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
      OverlayModel.advance(current, width, height, delta, root.overlaySpeed,
        root.overlayConfig.items.length)
      for (var j = 0; j < current.length; j++) markParticle(current[j])
      frameTick++
      syncParticleIndices()
    }
    onSourceKeyChanged: syncImageSources()
    onImageSourcesChanged: reloadCanvasImages()
    onItemMetaChanged: syncParticleIndices()
    onCanvasItemChanged: if (canvasItem && hasStaticItems) {
      reloadCanvasImages()
      canvasItem.requestPaint()
    }
    onWidthChanged: resetParticles()
    onHeightChanged: resetParticles()
    onLoaderRevisionChanged: if (canvasItem && hasStaticItems) canvasItem.requestPaint()
    Component.onCompleted: {
      syncImageSources()
      reloadCanvasImages()
      resetParticles()
    }
    Connections {
      target: root
      function onOverlayItemsKeyChanged() { seasonalWindow.resetParticles() }
      function onOverlayCountChanged() { seasonalWindow.resetParticles() }
      function onOverlaySizeChanged() {
        if (seasonalWindow.canvasItem && seasonalWindow.hasStaticItems)
          seasonalWindow.canvasItem.requestPaint()
      }
      function onOverlayOpacityChanged() {
        if (seasonalWindow.canvasItem && seasonalWindow.hasStaticItems)
          seasonalWindow.canvasItem.requestPaint()
      }
    }
    FrameAnimation {
      running: root.overlayEnabled && root.overlayCount > 0
          && root.overlayConfig.items.length > 0
          && seasonalWindow.visible && seasonalWindow.width > 0 && seasonalWindow.height > 0
      onTriggered: seasonalWindow.advanceParticles(frameTime)
    }
    // Only static images use the canvas; glyph and GIF-only overlays skip the
    // per-monitor framebuffer entirely.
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
          ctx.globalAlpha = root.overlayOpacity
          var i, particle, meta, box, extent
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
        opacity: root.overlayOpacity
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
              || particle.itemIndex < 0 || particle.itemIndex >= root.overlayConfig.items.length)
            return ""
          return String(root.overlayConfig.items[particle.itemIndex] || "")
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
        color: root.overlayColor
        opacity: root.overlayOpacity
        font.family: Style.font.family
        font.pixelSize: root.overlaySize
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
  Variants {
    model: root.overlayEnabled ? Quickshell.screens : []
    delegate: Component {
      SeasonalOverlayWindow {
        required property var modelData
        overlayScreen: modelData
      }
    }
  }
  PanelWindow {
    id: win
    screen: root.islandScreen
    anchors { top: true }
    margins.top: 0
    implicitWidth: 720
    implicitHeight: 520
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // A fullscreen client can cover the Top layer's input surface. Raise
    // the masked island to Overlay while fullscreen tuck or any PiP is active.
    WlrLayershell.layer: (root.fullscreenActive && root.fullscreenTuck)
      || root.pipWindowOn || root.appPipAddresses.length > 0
      ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: "maestro-island"
    WlrLayershell.keyboardFocus: (root.settingsMenuOpen || root.trayMenuOpen || root.wifiPromptOpen || root.launcherOpen) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: Region { item: hitZone }

    // Escape returns from a menu to the card, or folds the card.
    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: (root.settingsMenuOpen || root.trayMenuOpen) && !root.wifiPromptOpen
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          if (root.wifiPromptOpen) root.closeWifiPrompt()
          else if (root.trayMenuOpen) {
            if (root.trayMenuDepth > 0) root.leaveTraySubmenu()
            else root.closeTrayMenu()
          } else if (root.settingsContextOpen) root.closeSettingsContext()
          else if (root.takeover === "lyrics") root.setLyricsOverlay(false)
          else root.closeSettingsMenu()
          return
        }
        if (root.wifiPromptOpen || root.settingsContextOpen) return
        if (root.trayMenuOpen && !root.settingsMenuOpen) {
          if (event.key === Qt.Key_Down) { root.trayNavMove(1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { root.trayNavMove(-1); event.accepted = true }
          else if (event.key === Qt.Key_Right) {
            var cur = root.trayNavCurrent()
            if (cur && cur.hasChildren) { root.triggerTrayEntry(cur); event.accepted = true }
            else if (root.trayWindowMoveOpen) { root.trayNavMove(1); event.accepted = true }
          }
          else if (event.key === Qt.Key_Left) {
            if (root.trayWindowMoveOpen && root.trayNavIndex > 0) { root.trayNavMove(-1); event.accepted = true }
            else if (root.trayMenuDepth > 0) { root.leaveTraySubmenu(); event.accepted = true }
          }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            var picked = root.trayNavCurrent()
            if (picked) { root.triggerTrayEntry(picked); event.accepted = true }
          }
        } else if (root.settingsMenuOpen && root.settingsFocus === "notifications") {
          if (event.key === Qt.Key_Delete) {
            var del = root.notifNavCurrent()
            if (del) { root.hideNotification(del); event.accepted = true }
          }
          else if (event.key === Qt.Key_Down) { root.notifNavMove(1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { root.notifNavMove(-1); event.accepted = true }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            var entry = root.notifNavCurrent()
            if (entry) { root.activateNotification(entry); event.accepted = true }
          }
        } else if (root.settingsMenuOpen && root.settingsFocus === "clipboard"
                   && !(clipSearchInput && clipSearchInput.activeFocus)) {
          if (event.key === Qt.Key_Down) { root.clipNavMove(1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { root.clipNavMove(-1); event.accepted = true }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            var clipPicked = root.clipNavCurrent()
            if (clipPicked) { root.copyClipboardEntry(clipPicked); event.accepted = true }
          }
        } else if (root.settingsMenuOpen && root.settingsFocus === "timer") {
          if (event.key === Qt.Key_Space) { root.timerToggle(); event.accepted = true }
        } else if (root.settingsMenuOpen && root.settingsFocus === "displays") {
          if (event.key === Qt.Key_Down) { root.displaysNavMove(1); event.accepted = true }
          else if (event.key === Qt.Key_Up) { root.displaysNavMove(-1); event.accepted = true }
          else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.focusDisplayAt(root.displaysNavIndex); event.accepted = true
          }
        }
      }
    }

    Item {
      id: hitZone
      // Not hovered: the pill plus the visible sliver. Hovered: one fixed
      // rectangle the tallest card fits in, so the cursor cannot outrun it.
      readonly property bool wide: root.hovered || root.settingsMenuOpen || root.trayMenuOpen || root.forcedOpen || root.launcherOpen
      readonly property real spanW: root.launcherOpen ? root.launcherWidth : root.maxCardW
      readonly property real spanH: root.launcherOpen ? root.launcherHeight : Math.max(root.maxCardH, root.targetH)
      x: wide ? (parent.width - spanW) / 2 - root.hoverMargin : pill.x
      y: 0
      width: wide ? spanW + 2 * root.hoverMargin : pill.width
      height: wide ? root.topGap + spanH + root.hoverMargin : pill.y + pill.height

      HoverHandler {
        id: islandHover
        Component.onCompleted: parent = win.contentItem
        onHoveredChanged: {
          if (root.takeover === "workspace" || root.pendingWorkspaceToast !== "") return
          if (hovered) {
            leaveTimer.stop()
            root.forcedOpen = false
            root.hovered = true
            root.applyLyricsTakeover()
          } else {
            leaveTimer.restart()
          }
        }
      }
    }

    // Glow sits behind the pill. The inverted mask cuts its color out of the
    // pill interior, so it remains an edge halo at low surface opacity.
    Rectangle {
      id: glow
      x: pill.x - 8
      y: pill.y - 6
      width: pill.width + 16
      height: pill.height + 12
      radius: pill.radius + 8
      color: root.glowColor
      opacity: root.glowStrength
      visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(220) } }
      layer.enabled: opacity > 0.01
      // Persistent glows (playing, recording, privacy indicators) only
      // need a soft halo; reserve the full blur for transient takeovers,
      // since the blurred layer re-renders whenever the pill changes.
      layer.effect: MultiEffect {
        blurEnabled: true
        blur: 1.0
        blurMax: root.takeover !== "" ? 28 : 14
        maskEnabled: true
        maskSource: glowMask
        maskInverted: true
      }
    }
    Item {
      id: glowMask
      x: glow.x
      y: glow.y
      width: glow.width
      height: glow.height
      visible: false
      layer.enabled: true
      Rectangle {
        x: pill.x - glow.x
        y: pill.y - glow.y
        width: pill.width
        height: pill.height
        radius: pill.radius
        color: "white"
        antialiasing: true
      }
    }

    Rectangle {
      id: pill
      anchors.horizontalCenter: parent.horizontalCenter
      y: root.tucked ? root.tuckedPeek - root.targetH : root.topGap
      color: "transparent"
      clip: true
      width: root.targetW
      height: root.targetH
      radius: Math.min(root.targetH / 2, 28)

      // ---- Album-art backdrop: the playing record's artwork, blurred and
      //      dimmed, sits under every card so the capsule carries the
      //      record's colours instead of flat black. It is the pill's first
      //      child, so the cards, menus and takeovers all draw over it. An
      //      alpha mask rounds the overscanned image to the capsule. The item
      //      extends past it by more than blurMax, so the blur's soft edge
      //      falls outside the mask instead of showing inside it. Two
      //      layers crossfade: the incoming artwork loads into the hidden
      //      one and only takes over once it is ready, so a track change
      //      never shows a blank beat.
      Item {
        id: artBackdrop
        x: -40; y: -40
        width: parent.width + 80; height: parent.height + 80
        opacity: root.surfaceOpacity
        visible: opacity > 0.001
        layer.enabled: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: artBackdropMask
        }
        readonly property string src: root.artBackdropSource
        property int live: 0
        function present(s) {
          if (s === "") return
          var next = live === 0 ? artLayerB : artLayerA
          // The first src change can arrive while this item is still being
          // built, before the layers exist; Component.onCompleted retries.
          if (!next) return
          if (String(next.source) === s) {
            // Already loading or showing s: Ready flips it live, and an
            // already-decoded layer can take over straight away.
            if (next.status === Image.Ready) live = (next === artLayerA) ? 0 : 1
            return
          }
          // Clear first: the layer has to drop its old texture and report
          // Ready again, so going back to a track it once showed still
          // swaps instead of sticking on the record now playing.
          next.source = ""
          next.source = s
        }
        onSrcChanged: present(src)
        Component.onCompleted: present(src)

        Rectangle {
          anchors.fill: parent
          color: "black"
        }
        Image {
          id: artLayerA
          anchors.fill: parent
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 560
          opacity: (root.artBackdropOn && artBackdrop.live === 0 ? 1 : 0) * root.artBackdropStrength
          Behavior on opacity { NumberAnimation { duration: Style.duration(300); easing.type: Easing.OutCubic } }
          // Blurred past recognition on purpose: this is a colour field,
          // not a picture — the dim under it is what keeps the cards
          // readable over a pale cover.
          layer.enabled: true
          layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32 }
          onStatusChanged: if (status === Image.Ready) artBackdrop.live = 0
        }
        Image {
          id: artLayerB
          anchors.fill: parent
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 560
          opacity: (root.artBackdropOn && artBackdrop.live === 1 ? 1 : 0) * root.artBackdropStrength
          Behavior on opacity { NumberAnimation { duration: Style.duration(300); easing.type: Easing.OutCubic } }
          layer.enabled: true
          layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32 }
          onStatusChanged: if (status === Image.Ready) artBackdrop.live = 1
        }
        Rectangle {
          anchors.fill: parent
          color: root.artBackdropDim
        }
      }
      Item {
        id: artBackdropMask
        x: artBackdrop.x
        y: artBackdrop.y
        width: artBackdrop.width
        height: artBackdrop.height
        visible: false
        layer.enabled: true
        Rectangle {
          x: -artBackdrop.x
          y: -artBackdrop.y
          width: pill.width
          height: pill.height
          radius: pill.radius
          color: "white"
          antialiasing: true
        }
      }
      Behavior on y      { NumberAnimation { duration: Style.duration(root.tucked ? 140 : 180); easing.type: Easing.OutCubic } }
      Behavior on width  { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      Behavior on height { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
      Behavior on radius { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

      property real hAcc: 0
      property real vNavAcc: 0
      property bool swiped: false
      property bool dragged: false
      // Plain wheel navigation: moves to the card or menu on the right
      // (dir +1) or on the left (dir -1), wrapping around. There are no
      // modifier tiers; scrollable item lists take the vertical wheel
      // themselves, so the wheel only moves between menus outside them.
      function stepNavigation(dir) {
        if (dir === 0) return false
        if (root.settingsMenuOpen || (root.menuSwitching && !root.pendingLyricsPage)) {
          if (!root.stepSettingsMenu(dir)) return false
        } else if (!root.stepPage(dir)) {
          return false
        }
        pill.swiped = true
        return true
      }
      function wheelVertical(dy) {
        if (dy === 0) return false
        gestureEnd.restart()
        if (pill.swiped || root.takeover !== "" || root.trayMenuOpen || root.launcherOpen) return false
        pill.vNavAcc += dy
        if (Math.abs(pill.vNavAcc) < 60) return false
        // Wheel up is a positive delta and steps to the card or menu on
        // the right; wheel down steps back to the one on the left.
        var dir = pill.vNavAcc > 0 ? 1 : -1
        pill.vNavAcc = 0
        return pill.stepNavigation(dir)
      }
      function wheelHorizontal(dx, dy) {
        gestureEnd.restart()
        // Touchpads leak some vertical motion into the horizontal axis;
        // only a sideways-dominant gesture turns the page or menu.
        if (dx === 0 || Math.abs(dx) <= Math.abs(dy)) return false
        if (pill.swiped || root.takeover !== "" || root.trayMenuOpen || root.launcherOpen) return false
        pill.hAcc += dx
        if (Math.abs(pill.hAcc) < 60) return false
        // Qt reports a swipe to the right as a negative x delta.
        var dir = pill.hAcc < 0 ? 1 : -1
        pill.hAcc = 0
        return pill.stepNavigation(dir)
      }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        orientation: Qt.Horizontal
        onWheel: function(event) {
          event.accepted = pill.wheelHorizontal(event.angleDelta.x, event.angleDelta.y)
        }
      }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        orientation: Qt.Vertical
        onWheel: function(event) {
          event.accepted = pill.wheelVertical(event.angleDelta.y)
        }
      }
      DragHandler {
        target: null
        acceptedButtons: Qt.LeftButton
        xAxis.enabled: true
        yAxis.enabled: false
        onTranslationChanged: {
          if (!active || pill.dragged || !root.expanded || root.takeover !== "" || root.settingsMenuOpen || root.trayMenuOpen || root.launcherOpen
              || Math.abs(translation.x) < 40) return
          root.stepPage(translation.x < 0 ? 1 : -1)
          pill.dragged = true
        }
        onActiveChanged: if (!active) pill.dragged = false
      }
      Timer { id: gestureEnd; interval: 220; onTriggered: { pill.swiped = false; pill.hAcc = 0; pill.vNavAcc = 0 } }
      TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
      }

      // Seconds only while a card actually shows them; minutes when idle.
      SystemClock {
        id: clock
        // Seconds only for the big clock card; the compact clock on the media
        // card (and the idle pill) is fine on minute precision.
        precision: root.expanded && root.takeover === "" && root.page === 0 && !root.hasMedia
          ? SystemClock.Seconds : SystemClock.Minutes
      }
      readonly property font baseFont: Qt.font({ family: Style.font.family, pixelSize: 13, bold: true })

      Item {
        id: view
        anchors.fill: parent
        readonly property bool idle: root.takeover === "" && !root.expanded
        readonly property bool cardsHidden: root.settingsMenuOpen || root.trayMenuOpen || root.launcherOpen
        readonly property bool card0: root.takeover === "" && root.expanded && !cardsHidden && root.page === 0
        readonly property bool card1: root.takeover === "" && root.expanded && !cardsHidden && root.page === 1
        readonly property bool card2: root.takeover === "" && root.expanded && !cardsHidden && root.page === 2
        readonly property bool card3: root.takeover === "" && root.expanded && !cardsHidden && root.page === 3

        // ---- Compact: clock, media and the always-on status glyphs.
        Row {
          id: compactRow
          anchors.centerIn: parent
          spacing: 10
          opacity: view.idle ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(100) } }

          Item {
            visible: root.hasMedia
            width: 16; height: 14
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
              model: [380, 520, 440, 600]
              delegate: Rectangle {
                required property int modelData
                required property int index
                x: index * 4.5
                width: 3; radius: 1.5
                height: 14
                anchors.verticalCenter: parent.verticalCenter
                transformOrigin: Item.Center
                scale: 0.3
                color: root.playing ? root.green : root.dim
                // Scale, not height: animating a layout property would
                // re-run the row layout on every frame.
                SequentialAnimation on scale {
                  running: root.playing && view.idle
                  loops: Animation.Infinite
                  NumberAnimation { to: 1; duration: modelData; easing.type: Easing.InOutSine }
                  NumberAnimation { to: 0.21; duration: modelData * 0.9; easing.type: Easing.InOutSine }
                }
              }
            }
          }
          T { text: Qt.formatTime(clock.date, "h:mm AP"); color: root.fg; font: pill.baseFont; anchors.verticalCenter: parent.verticalCenter }
          T {
            visible: root.hasMedia
            width: 90
            text: root.hasMedia ? root.player.trackTitle : ""
            elide: Text.ElideRight
            anchors.verticalCenter: parent.verticalCenter
          }
          T {
            visible: root.timerActive
            text: root.timerFormat(root.timerRemaining)
            color: root.timerRunning
              ? (root.timerPhase === "break" ? root.green : root.fg) : root.dim
            font.pixelSize: pill.baseFont.pixelSize; font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
          Repeater {
            model: root.privacyItems.filter(function(i) { return i.on })
            delegate: G {
              required property var modelData
              text: modelData.glyph
              color: modelData.tint
              anchors.verticalCenter: parent.verticalCenter
            }
          }
          Repeater {
            model: root.statusItems.filter(function(i) { return i.on })
            delegate: G {
              required property var modelData
              text: modelData.glyph
              color: modelData.urgent ? root.urgent : root.dim
              anchors.verticalCenter: parent.verticalCenter
            }
          }
          Item {
            id: spriteSpacer
            visible: root.spriteOn && !root.tucked && root.takeover === ""
              && !root.spriteSuppressedByMenu
            width: root.spriteOn && !root.spriteSuppressedByMenu ? root.spriteW : 0
            height: root.spriteH
            anchors.verticalCenter: parent.verticalCenter
          }
        }
        Item {
          id: spriteSlot
          x: compactRow.x + spriteSpacer.x
          y: compactRow.y + spriteSpacer.y
          width: root.spriteW
          height: root.spriteH
          visible: root.spriteOn && !root.tucked && root.takeover === ""
            && !root.spriteSuppressedByMenu
            && !root.expanded
          clip: true
          AnimatedImage {
            id: spriteImage
            height: parent.height
            width: parent.width * root.spriteEffFrames
            x: -root.spriteFrame * parent.width
            y: 0
            source: root.spriteSource
            // A GIF keeps dancing on its own while the pill shows it,
            // music or not; a PNG strip only leaves its rest frame while
            // music plays (the timer above steps it).
            playing: root.spriteOn && !root.tucked
              && (root.playing || root.spriteIsGif)
              && (root.takeover === "" || root.takeover === "lyrics")
              && !root.spriteSuppressedByMenu
            smooth: root.spriteIsGif
            asynchronous: true
            onStatusChanged: if (status === Image.Error) root.spriteBroken = true
          }
        }

        // ---- Notification takeover
        Row {
          anchors { fill: parent; leftMargin: 18; rightMargin: 14 }
          spacing: 12
          opacity: root.takeover === "notif" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(130) } }
          Rectangle {
            width: 36; height: 36; radius: 10; color: root.chip
            anchors.verticalCenter: parent.verticalCenter
            T {
              visible: root.notificationIconSource === ""
              anchors.centerIn: parent
              text: root.tAppName ? root.tAppName.charAt(0).toUpperCase() : "󰂚"
              color: root.fg; font.pixelSize: 16; font.bold: true
            }
            Image {
              anchors.centerIn: parent
              width: 22; height: 22
              source: root.notificationIconSource
              sourceSize: Qt.size(44, 44)
              fillMode: Image.PreserveAspectFit
              visible: status === Image.Ready
              smooth: true
            }
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 100
            spacing: 1
            T {
              width: parent.width
              text: root.tTitle; elide: Text.ElideRight
              color: root.fg; font.pixelSize: 14; font.bold: true
            }
            T {
              width: parent.width
              text: root.tBody; elide: Text.ElideRight
              font.pixelSize: 12
            }
            TapHandler { onTapped: root.dismissNotification() }
          }
          IconBtn {
            glyph: "󰅖"
            ink: root.dim
            box: 28
            anchors.verticalCenter: parent.verticalCenter
            onHit: root.dismissNotification()
          }
        }

        // ---- Screenshot takeover: the new capture itself, tap to open it.
        Row {
          anchors { fill: parent; leftMargin: 18; rightMargin: 14 }
          spacing: 12
          opacity: root.takeover === "screenshot" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(130) } }
          Rectangle {
            width: 36; height: 36; radius: 10; color: root.chip
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            Image {
              id: shotThumb
              anchors.fill: parent
              source: root.screenshotTakeoverSource
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              visible: status === Image.Ready && String(source || "").length > 0
            }
            G {
              anchors.centerIn: parent
              visible: !shotThumb.visible
              text: "󰹑"
              color: root.fg; font.pixelSize: 16
            }
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 100
            spacing: 1
            T {
              width: parent.width
              text: root.tTitle; elide: Text.ElideRight
              color: root.fg; font.pixelSize: 14; font.bold: true
            }
            T {
              width: parent.width
              text: root.tBody; elide: Text.ElideRight
              font.pixelSize: 12
            }
            TapHandler { onTapped: root.openLastScreenshot() }
          }
          IconBtn {
            glyph: "󰅖"
            ink: root.dim
            box: 28
            anchors.verticalCenter: parent.verticalCenter
            onHit: root.endTakeover()
          }
        }

        // ---- Focus timer complete flash
        Row {
          anchors.centerIn: parent
          spacing: 10
          opacity: root.takeover === "timer" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(100) } }
          G {
            text: "󰅐"
            color: root.accent
            font.pixelSize: 18
            anchors.verticalCenter: parent.verticalCenter
          }
          Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            T {
              text: root.tTitle
              color: root.fg; font.pixelSize: 14; font.bold: true
            }
            T {
              text: root.tBody
              font.pixelSize: 11
            }
          }
        }

        // ---- Lyrics overlay: current and next line, inside the pill.
        //      Tapping the pill turns it off (the lyrics-page chip too).
        Item {
          visible: root.takeover === "lyrics" && root.lyricsOverlayShouldShow() && root.overlayThumbOn
          anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
          width: 44; height: 44
          Rectangle {
            anchors.fill: parent; radius: 12; color: root.chip
            Canvas {
              id: thumbCanvas
              anchors.fill: parent
              antialiasing: true
              onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                if (thumbLoader.status !== Image.Ready) return
                var iw = thumbLoader.sourceSize.width
                var ih = thumbLoader.sourceSize.height
                if (iw <= 0 || ih <= 0) return
                var scale = Math.max(width / iw, height / ih)
                var dw = iw * scale
                var dh = ih * scale
                var r = 12
                ctx.save()
                ctx.beginPath()
                ctx.moveTo(r, 0)
                ctx.lineTo(width - r, 0)
                ctx.arcTo(width, 0, width, r, r)
                ctx.lineTo(width, height - r)
                ctx.arcTo(width, height, width - r, height, r)
                ctx.lineTo(r, height)
                ctx.arcTo(0, height, 0, height - r, r)
                ctx.lineTo(0, r)
                ctx.arcTo(0, 0, r, 0, r)
                ctx.closePath()
                ctx.clip()
                ctx.drawImage(thumbLoader, (width - dw) / 2, (height - dh) / 2, dw, dh)
                ctx.restore()
              }
            }
            Image {
              id: thumbLoader
              visible: false
              source: root.hasMedia ? (root.player.trackArtUrl || "") : ""
              asynchronous: true
              onStatusChanged: if (status === Image.Ready) thumbCanvas.requestPaint()
            }
          }
        }
        Column {
          anchors.centerIn: parent
          // Wrapping needs the final pill width up front: keyed off the
          // animating width, the height target would balloon while the pill
          // grows from its compact size and then shrink again. With the
          // sprite on, the pill grows by its slot and the text stays
          // centred in the pill, stopping exactly where the sprite starts.
          width: root.spriteOn ? root.targetW - 28 - 2 * root.spriteW
            : root.targetW - 36 - (root.overlayThumbOn ? 72 : 0)
          visible: root.takeover === "lyrics" && root.lyricsOverlayShouldShow() && !root.launcherOpen
            && !root.settingsMenuOpen && !root.trayMenuOpen
          TapHandler { onTapped: root.setLyricsOverlay(false) }
          Column {
            id: lyricOverlayLines
            width: parent.width
            spacing: 2
            T {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WrapAtWordBoundaryOrAnywhere
              text: root.lyrics && root.lyricIndex >= 0 && root.lyricIndex < root.lyrics.lines.length
                ? root.lyrics.lines[root.lyricIndex].text : ""
              color: root.fg; font.pixelSize: 15; font.bold: true
            }
            T {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WrapAtWordBoundaryOrAnywhere
              text: root.lyrics && root.lyricIndex >= 0 && root.lyricIndex + 1 < root.lyrics.lines.length
                ? root.lyrics.lines[root.lyricIndex + 1].text : ""
              color: root.dim
              font.pixelSize: 12
            }
          }
          SequentialAnimation {
            id: lyricOverlayFade
            NumberAnimation { target: lyricOverlayLines; property: "opacity"; to: 0.25; duration: 90 }
            NumberAnimation { target: lyricOverlayLines; property: "opacity"; to: 1; duration: 160 }
          }
        }

        // The sprite keeps dancing at the overlay pill's right edge.
        Item {
          visible: root.takeover === "lyrics" && root.lyricsOverlayShouldShow() && root.spriteOn
            && !root.spriteSuppressedByMenu
          anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
          width: root.spriteW; height: root.spriteH
          clip: true
          TapHandler { onTapped: root.setLyricsOverlay(false) }
          AnimatedImage {
            id: spriteOverlayImage
            height: parent.height
            width: parent.width * root.spriteEffFrames
            x: -root.spriteFrame * parent.width
            y: 0
            source: root.spriteSource
            playing: root.spriteOn && !root.tucked
              && (root.playing || root.spriteIsGif)
              && root.takeover === "lyrics"
              && !root.spriteSuppressedByMenu
            smooth: root.spriteIsGif
            asynchronous: true
            onStatusChanged: if (status === Image.Error) root.spriteBroken = true
          }
        }

        // ---- Volume / brightness takeover
        Row {
          anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
          spacing: 12
          opacity: root.takeover === "volume" || root.takeover === "brightness" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
          G { width: 24; anchors.verticalCenter: parent.verticalCenter; text: root.tIcon; font.pixelSize: 20 }
          Rectangle {
            width: parent.width - 24 - 48 - 24; height: 6; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: root.chip
            Rectangle {
              height: parent.height; radius: 3; color: root.fg
              width: parent.width * root.tValue
              Behavior on width { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
            }
          }
          T {
            width: 48
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.tTitle; color: root.fg; font: pill.baseFont
          }
        }

        // ---- Workspace / caps lock flash
        Row {
          anchors.centerIn: parent
          spacing: 10
          opacity: root.takeover === "workspace" || root.takeover === "caps" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(100) } }
          G {
            text: root.tIcon
            color: root.takeover === "caps" ? root.accent : root.dim
            font.pixelSize: 18
            anchors.verticalCenter: parent.verticalCenter
          }
          T {
            text: root.tTitle
            color: root.fg
            font.pixelSize: root.takeover === "caps" ? 15 : 22; font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // ---- Charger arrival: the battery fills green, a bolt pops in and a
        //      light sweeps across it.
        Item {
          anchors.fill: parent
          opacity: root.takeover === "charging" || root.takeover === "unplugged" ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
          Row {
            anchors.centerIn: parent
            spacing: 14
            scale: root.takeover === "charging" ? 1 : 0.94
            Behavior on scale { SpringAnimation { spring: 4.8; damping: 0.5; epsilon: 0.01 } }
            Item {
              width: 66; height: 32
              anchors.verticalCenter: parent.verticalCenter
              Rectangle {
                x: 62; y: 9; width: 4; height: 14; radius: 2
                color: root.takeover === "charging" ? root.green : root.dim
              }
              Rectangle {
                anchors.centerIn: battBody
                width: 74; height: 42; radius: 21
                color: Qt.rgba(root.green.r, root.green.g, root.green.b, 0.16)
                visible: root.takeover === "charging"
                SequentialAnimation on scale {
                  running: root.takeover === "charging"
                  loops: Animation.Infinite
                  NumberAnimation { to: 1.12; duration: 1100; easing.type: Easing.InOutSine }
                  NumberAnimation { to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
                }
              }
              Rectangle {
                id: battBody
                width: 62; height: 32; radius: 9
                color: "transparent"
                border.width: 2
                border.color: root.takeover === "charging" ? root.green : root.dim
              }
              Rectangle {
                id: battClip
                x: 3; y: 3; width: 56; height: 26; radius: 6
                color: "transparent"
                clip: true
                Rectangle {
                  height: parent.height; radius: 4
                  width: parent.width * root.chargeFill
                  color: root.takeover === "charging" ? root.green : root.orange
                  Rectangle {
                    visible: root.takeover === "charging"
                    width: 18; height: parent.height; radius: 4
                    x: root.chargeSheen * (battClip.width + 18) - 18
                    color: Qt.rgba(1, 1, 1, 0.20)
                  }
                }
              }
              Canvas {
                visible: root.takeover === "charging"
                width: 18; height: 22
                anchors.centerIn: battBody
                scale: root.chargePop
                onPaint: {
                  var ctx = getContext("2d")
                  ctx.reset()
                  ctx.beginPath()
                  ctx.moveTo(11, 0)
                  ctx.lineTo(2, 12)
                  ctx.lineTo(8, 12)
                  ctx.lineTo(6, 22)
                  ctx.lineTo(16, 9)
                  ctx.lineTo(10, 9)
                  ctx.closePath()
                  ctx.fillStyle = "#ffffff"
                  ctx.fill()
                }
              }
            }
            Column {
              anchors.verticalCenter: parent.verticalCenter
              spacing: 1
              T {
                text: root.takeover === "charging" ? root.chargeTitle : strings.t("battery.onBattery")
                color: root.takeover === "charging" ? root.green : root.fg
                font.pixelSize: 15; font.bold: true
              }
              T { text: root.powerSubtitle }
            }
          }
        }
        // ================= Page 0: now playing + status =================
        Item {
          x: 16; y: 14; width: parent.width - 32; height: 80
          opacity: view.card0 && root.hasMedia ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

          Rectangle {
            id: art
            width: 80; height: 80; radius: 14; color: root.chip; clip: true
            Image {
              anchors.fill: parent
              source: root.hasMedia ? (root.player.trackArtUrl || "") : ""
              fillMode: Image.PreserveAspectCrop
              sourceSize: root.player === mpvPlayer ? Qt.size(320, 180) : Qt.size(0, 0)
              asynchronous: true
            }
          }
          Column {
            anchors { left: art.right; leftMargin: 14; right: parent.right; rightMargin: 112; top: parent.top }
            spacing: 2
            T {
              width: parent.width
              text: root.hasMedia ? root.player.trackTitle : ""
              elide: Text.ElideRight
              color: root.fg; font.pixelSize: 15; font.bold: true
            }
            T {
              width: parent.width
              text: root.hasMedia ? (root.player.trackArtist || root.mediaPlayerName) : ""
              elide: Text.ElideRight
            }
          }
          Row {
            anchors { left: art.right; leftMargin: 14; bottom: parent.bottom }
            spacing: 22
            Repeater {
              model: ["prev", "toggle", "next", "repeat", "pip"]
              delegate: G {
                required property string modelData
                visible: modelData === "pip"
                  || (root.player && (root.player.canControl || root.player === mpvPlayer))
                text: modelData === "prev" ? "󰒮"
                  : (modelData === "next" ? "󰒭"
                  : (modelData === "repeat" ? "󰑖"
                  : (modelData === "pip" ? "󰹗" : (root.playing ? "󰏤" : "󰐊"))))
                opacity: modelData !== "pip" && root.player === mpvPlayer && !root.mpvIpcAvailable ? 0.45 : 1
                color: ((modelData === "repeat" && root.repeatActive)
                    || (modelData === "pip" && root.pipWindowOn))
                  ? root.accent : (ma.pressed ? root.dim : root.fg)
                font.pixelSize: 24
                scale: ma.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Style.duration(80) } }
                Behavior on color { ColorAnimation { duration: Style.duration(120) } }
                MouseArea {
                  id: ma
                  anchors.fill: parent; anchors.margins: -6
                  hoverEnabled: true
                  onEntered: root.showTip(root.player === mpvPlayer && !root.mpvIpcAvailable
                    && modelData !== "pip" ? "Enable mpv IPC and restart mpv"
                    : (modelData === "prev" ? "Previous"
                    : (modelData === "next" ? "Next"
                    : (modelData === "repeat" ? (root.repeatActive ? "Repeat: on" : "Repeat: off")
                    : (modelData === "pip" ? (root.pipWindowOn
                      ? "Picture-in-picture: on · " + root.mediaPlayerName
                      : (root.player === mpvPlayer && !root.mpvIpcAvailable
                        ? "Picture-in-picture · Enable mpv IPC and restart mpv" : "Picture-in-picture"))
                    : (root.playing ? "Pause" : "Play"))))), parent)
                  onExited: root.hideTip(parent)
                  onClicked: {
                    var p = root.player
                    if (!p) return
                    if (modelData !== "pip" && !p.canControl) return
                    if (modelData === "prev") p.previous()
                    else if (modelData === "next") p.next()
                    else if (modelData === "repeat") root.toggleRepeat()
                    else if (modelData === "pip") root.pipOn = !root.pipOn
                    else p.togglePlaying()
                  }
                }
              }
            }
          }

          // A small clock keeps the time and date visible while a track plays.
          // It tucks under the shortcut chips so the card still reads at a glance.
          Item {
            id: miniClock
            anchors { right: parent.right; top: parent.top; topMargin: 30 }
            width: Math.max(miniTime.implicitWidth, miniDate.implicitWidth)
            height: miniTime.implicitHeight + miniDate.implicitHeight + 1
            T {
              id: miniTime
              anchors { right: parent.right; top: parent.top }
              text: Qt.formatTime(clock.date, "h:mm AP")
              color: root.fg; font.pixelSize: 15; font.bold: true
            }
            T {
              id: miniDate
              anchors { right: parent.right; top: miniTime.bottom; topMargin: 1 }
              text: Qt.formatDate(clock.date, "ddd, d MMM")
              font.pixelSize: 10
            }
          }
        }

        // Seek bar with timestamps; click to seek where the player allows it.
        Item {
          x: 18; y: 102; width: parent.width - 36; height: 20
          opacity: view.card0 && root.hasMedia && root.len > 0 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          T {
            id: posText
            anchors.verticalCenter: parent.verticalCenter
            text: root.fmt(root.pos); font.pixelSize: 10
          }
          T {
            id: lenText
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: root.fmt(root.len); font.pixelSize: 10
          }
          Rectangle {
            id: track
            anchors { left: posText.right; right: lenText.left; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
            height: 4; radius: 2; color: root.chip
            Rectangle {
              height: parent.height; radius: 2; color: root.fg
              // length is the full track duration, so the bar and the click
              // target are both a plain fraction of it.
              width: root.len > 0
                ? parent.width * Math.max(0, Math.min(1, root.pos / root.len)) : 0
              Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.Linear } }
            }
            MouseArea {
              anchors.fill: parent; anchors.topMargin: -8; anchors.bottomMargin: -8
              hoverEnabled: true
              onEntered: root.showTip("Seek", parent)
              onExited: root.hideTip(parent)
              onClicked: function(mouse) {
                var p = root.player
                if (p && p.canSeek && p.positionSupported && root.len > 0) {
                  root.seekPlayer(p, root.len * Math.max(0, Math.min(1, mouse.x / width)))
                  root.syncPosition()
                }
              }
            }
          }
        }

        // Clock card when nothing is playing.
        Column {
          x: 0; y: 18; width: parent.width
          spacing: 2
          opacity: view.card0 && !root.hasMedia ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          T {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(clock.date, "h:mm:ss AP")
            color: root.fg; font.pixelSize: 26; font.bold: true
          }
          T {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(clock.date, "dddd, d MMMM")
            font.pixelSize: 13
          }
        }

        // Footer: status toggles on the left, menu shortcuts on the right.
        Item {
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 20 }
          height: 26
          opacity: view.card0 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(170) } }

          Row {
            spacing: 2
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
              model: root.statusItems
              delegate: RoundChip {
                required property var modelData
                box: 24
                glyph: modelData.glyph
                tip: modelData.label + (modelData.on ? " · on" : " · off")
                active: modelData.on
                activeFill: modelData.urgent ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.25) : root.chip
                ink: modelData.on ? (modelData.urgent ? root.urgent : root.fg) : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                onHit: root.pressStatus(modelData.kind)
              }
            }
          }

          Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4
            RoundChip {
              box: 24
              glyph: root.weatherReport ? root.weatherReport.glyph : "󰖐"
              tip: root.weatherReport
                ? root.weatherReport.temp + " · " + root.weatherReport.condition + " · " + strings.t("weather.title")
                : strings.t("weather.title")
              onHit: root.toggleSettingsMenu("weather")
            }
            T {
              visible: root.weatherEnabled && root.weather !== ""
              text: root.weather
              font.pixelSize: 10
              anchors.verticalCenter: parent.verticalCenter
            }
            RoundChip {
              box: 24
              glyph: "󰥔"
              tip: strings.t("clocks.title")
              onHit: root.toggleSettingsMenu("clocks")
            }
            RoundChip {
              box: 24
              glyph: "󱚣"
              ink: root.agentsAlert ? root.urgent : root.fg
              active: root.agentsAlert
              activeFill: Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.22)
              tip: strings.t("agents.title") + (root.agentsAlert ? " · " + strings.t("agents.nearLimit") : "")
              onHit: root.toggleSettingsMenu("agents")
            }
            RoundChip {
              box: 24
              glyph: "󰂚"
              ink: root.notifUnread > 0 ? root.urgent : root.fg
              active: root.notifUnread > 0
              activeFill: Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.22)
              tip: strings.t("notifications.title")
                + (root.notifUnread > 0
                   ? " · " + strings.tn("notifications.unread", root.notifUnread).arg(root.notifUnread)
                   : "")
              onHit: root.toggleSettingsMenu("notifications")
            }
            T {
              visible: root.notifUnread > 0
              text: root.notifUnread > 9 ? "9+" : String(root.notifUnread)
              color: root.urgent
              font.pixelSize: 10; font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
            RoundChip {
              box: 24
              glyph: "󰅐"
              ink: root.timerRunning ? root.fg : root.dim
              active: root.timerRunning
              activeFill: root.chip
              tip: strings.t("timer.title")
                + (root.timerActive ? " · " + root.timerFormat(root.timerRemaining) : "")
              onHit: root.toggleSettingsMenu("timer")
            }
            T {
              visible: root.timerActive
              text: root.timerFormat(root.timerRemaining)
              color: root.timerRunning ? root.fg : root.dim
              font.pixelSize: 10; font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
            RoundChip {
              box: 24
              glyph: "󰧾"
              ink: root.overlayEnabled ? root.fg : root.dim
              active: root.overlayEnabled
              activeFill: root.chip
              tip: strings.t("overlay.title")
                + " · " + (root.overlayEnabled ? strings.t("overlay.enabled") : strings.t("overlay.disabled"))
              onHit: root.toggleSettingsMenu("overlay")
            }
            RoundChip {
              visible: root.monitorCount > 1
              box: 24
              glyph: "󰍹"
              active: root.screenChoice !== "primary"
              tip: strings.t("displays.title")
                + (root.islandScreenName !== "" ? " · " + root.islandScreenName : "")
              onHit: root.toggleSettingsMenu("displays")
            }
          }
        }

        // ================= Page 1: controls =================
        Column {
          x: 16; y: 14; width: parent.width - 32
          spacing: 6
          opacity: view.card1 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

          SliderRow {
            glyph: root.volGlyph()
            label: "Output"
            value: Math.max(0, root.vol)
            readout: root.muted ? "Muted" : Math.round(Math.max(0, root.vol) * 100) + "%"
            dimmed: root.muted
            chevron: root.hasBarEntry("omarchy.audio")
            tip: "Open audio panel"
            panelId: "omarchy.audio"
            onMoved: function(v) { if (root.sink && root.sink.audio) root.sink.audio.volume = v }
            onMute: root.toggleMute()
          }

          Column {
            visible: root.audioSinks.length > 0
            width: parent.width
            spacing: 2
            Repeater {
              model: root.audioSinks
              delegate: Item {
                required property var modelData
                readonly property bool isDefault: Pipewire.defaultAudioSink !== null
                  && Pipewire.defaultAudioSink.id === modelData.id
                width: parent.width; height: 24
                Rectangle {
                  anchors.fill: parent
                  radius: 6
                  color: sinkRowMouse.containsMouse ? root.chip : "transparent"
                }
                G {
                  x: 2; width: 18
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  text: isDefault ? "󰄬" : ""
                  color: root.fg; font.pixelSize: 11
                }
                G {
                  x: 22; width: 18
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  text: "󰕾"
                  color: isDefault ? root.fg : root.dim
                  font.pixelSize: 13
                }
                T {
                  x: 44; width: parent.width - 44 - 52
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(modelData.description || modelData.nickname || modelData.name || "")
                  elide: Text.ElideRight
                  color: isDefault ? root.fg : root.dim
                }
                T {
                  anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                  text: modelData.audio && modelData.audio.muted ? "Muted"
                    : (modelData.audio ? Math.round(modelData.audio.volume * 100) + "%" : "")
                  color: root.dim; font.pixelSize: 10
                }
                MouseArea {
                  id: sinkRowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setAudioSink(modelData)
                }
              }
            }
          }

          // Per-app mixer: playing and recording streams with a mute toggle
          // and volume slider each. Capped at four rows; the rest open the
          // audio panel.
          Column {
            visible: root.audioStreams.length > 0
            width: parent.width
            spacing: 2
            Item {
              width: parent.width; height: 16
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: "Applications"
                color: root.dim
                font.pixelSize: 10
              }
            }
            Repeater {
              model: root.audioStreamRows
              delegate: Item {
                id: streamRow
                required property var modelData
                readonly property var audio: modelData.node ? modelData.node.audio : null
                readonly property bool muted: audio ? audio.muted : false
                width: parent.width; height: 30
                G {
                  x: 0; width: 22
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.isInput ? (streamRow.muted ? "󰍭" : "󰍬")
                    : (streamRow.muted ? "󰝟" : "󰕾")
                  color: streamRow.muted ? root.dim : root.fg
                  font.pixelSize: 15
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (streamRow.audio) streamRow.audio.muted = !streamRow.audio.muted
                  }
                }
                Item {
                  x: 26; width: 16; height: 16
                  anchors.verticalCenter: parent.verticalCenter
                  Image {
                    id: streamIconImg
                    anchors.fill: parent
                    source: String(modelData.icon || "")
                    sourceSize: Qt.size(32, 32)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready && String(source || "").length > 0
                  }
                  G {
                    anchors.centerIn: parent
                    visible: !streamIconImg.visible
                    text: "󰀻"
                    color: root.dim
                    font.pixelSize: 12
                  }
                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.showTip("Open " + streamRow.modelData.app, parent)
                    onExited: root.hideTip(parent)
                    onClicked: root.activateAudioStream(streamRow.modelData)
                  }
                }
                T {
                  x: 46; width: 100
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.app
                  elide: Text.ElideRight
                  color: streamRow.muted ? root.dim : root.fg
                }
                Ui.PanelSlider {
                  x: 150; width: streamRow.width - 196
                  anchors.verticalCenter: parent.verticalCenter
                  value: streamRow.audio ? Math.max(0, streamRow.audio.volume) : 0
                  step: 0.05
                  fillColor: root.fg; knobColor: root.fg; trackColor: root.chip
                  onMoved: function(v) { if (streamRow.audio) streamRow.audio.volume = v }
                  onRightClicked: if (streamRow.audio) streamRow.audio.muted = !streamRow.audio.muted
                }
                T {
                  width: 42; horizontalAlignment: Text.AlignRight
                  anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                  text: streamRow.muted ? "Muted"
                    : Math.round((streamRow.audio ? Math.max(0, streamRow.audio.volume) : 0) * 100) + "%"
                  color: streamRow.muted ? root.dim : root.fg
                  font.pixelSize: 10
                }
              }
            }
            Item {
              visible: root.audioStreamExtra > 0
              width: parent.width; height: 20
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: "+" + root.audioStreamExtra + " more applications"
                color: root.dim
                font.pixelSize: 10
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openPanel("omarchy.audio")
              }
            }
          }

          SliderRow {
            visible: root.source !== null
            height: visible ? 30 : 0
            glyph: root.micMuted ? "󰍭" : "󰍬"
            label: "Microphone"
            value: Math.max(0, root.micVol)
            readout: root.micMuted ? "Muted" : Math.round(Math.max(0, root.micVol) * 100) + "%"
            dimmed: root.micMuted
            chevron: root.hasBarEntry("omarchy.audio")
            tip: "Open audio panel"
            panelId: "omarchy.audio"
            onMoved: function(v) { if (root.source && root.source.audio) root.source.audio.volume = v }
            onMute: root.toggleMicMute()
          }

          Column {
            visible: root.audioSources.length > 0
            width: parent.width
            spacing: 2
            Repeater {
              model: root.audioSources
              delegate: Item {
                required property var modelData
                readonly property bool isDefault: Pipewire.defaultAudioSource !== null
                  && Pipewire.defaultAudioSource.id === modelData.id
                width: parent.width; height: 24
                Rectangle {
                  anchors.fill: parent
                  radius: 6
                  color: srcRowMouse.containsMouse ? root.chip : "transparent"
                }
                G {
                  x: 2; width: 18
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  text: isDefault ? "󰄬" : ""
                  color: root.fg; font.pixelSize: 11
                }
                G {
                  x: 22; width: 18
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  text: "󰍬"
                  color: isDefault ? root.fg : root.dim
                  font.pixelSize: 13
                }
                T {
                  x: 44; width: parent.width - 44 - 52
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(modelData.description || modelData.nickname || modelData.name || "")
                  elide: Text.ElideRight
                  color: isDefault ? root.fg : root.dim
                }
                T {
                  anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                  text: modelData.audio && modelData.audio.muted ? "Muted"
                    : (modelData.audio ? Math.round(modelData.audio.volume * 100) + "%" : "")
                  color: root.dim; font.pixelSize: 10
                }
                MouseArea {
                  id: srcRowMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setAudioSource(modelData)
                }
              }
            }
          }

          SliderRow {
            visible: root.brightnessAvailable
            height: visible ? 30 : 0
            glyph: "󰃠"
            label: "Display"
            value: Math.max(0, root.brightVal)
            readout: Math.round(Math.max(0, root.brightVal) * 100) + "%"
            stepSize: 0.01
            live: false
            chevron: root.hasBarEntry("omarchy.monitor")
            tip: "Open display panel"
            panelId: "omarchy.monitor"
            onReleased: function(v) { Quickshell.execDetached(["omarchy-brightness-display", "--no-osd", Math.round(v * 100) + "%"]) }
          }

          Row {
            spacing: 8
            visible: root.footerPanels.length > 0
            Repeater {
              model: root.footerPanels
              delegate: Item {
                required property var modelData
                readonly property bool isPower: modelData.id === "omarchy.power"
                width: isPower && root.batteryPresent ? 26 + 8 + powerText.implicitWidth : 26
                height: 26
                RoundChip {
                  id: powerChip
                  box: 26
                  glyph: isPower && root.batteryPresent ? root.batteryGlyph : modelData.glyph
                  tip: modelData.label + " panel"
                  onHit: root.openPanel(modelData.id)
                }
                T {
                  id: powerText
                  visible: isPower && root.batteryPresent
                  anchors { left: powerChip.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
                  text: strings.t("battery.title") + " " + Math.round(root.batteryFraction * 100) + "%"
                  color: root.fg
                  font.pixelSize: 11
                }
              }
            }
          }

          // Other bar widgets. These are discovered from the live bar layout,
          // so a third-party plugin gets a chip without the Island knowing
          // about it in advance. Wrapping keeps a crowded bar inside the card.
          Item {
            visible: root.barWidgets.length > 0
            width: parent.width
            height: visible ? pluginsFlow.implicitHeight : 0
            T {
              id: pluginsCaption
              anchors.verticalCenter: parent.verticalCenter
              text: "Plugins"
              font.pixelSize: 10
            }
            Flow {
              id: pluginsFlow
              anchors { left: pluginsCaption.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
              spacing: 8
              Repeater {
                model: root.barWidgets
                delegate: RoundChip {
                  required property var modelData
                  box: 26
                  glyph: modelData.glyph
                  tip: modelData.label + (modelData.category !== "" ? " · " + modelData.category : "")
                  onHit: root.openPanel(modelData.id)
                }
              }
            }
          }

          // Running apps and tray-only apps: one chip per app. Left click focuses
          // a running window (or runs a tray item's primary action); right click
          // opens the app's tray menu when it has one.
          Item {
            visible: root.trayRowVisible
            width: parent.width; height: visible ? 28 : 0
            T { id: trayCaption; anchors.verticalCenter: parent.verticalCenter; text: "Apps"; font.pixelSize: 10 }
            Row {
              anchors { left: trayCaption.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
              spacing: 6
              Repeater {
                model: root.trayVisibleItems
                delegate: Rectangle {
                  required property var modelData
                  width: 28; height: 28; radius: 8
                  color: trayChip.containsMouse ? root.chip : "transparent"
                  Behavior on color { ColorAnimation { duration: Style.duration(80) } }
                  TrayGlyph {
                    id: appRowGlyph
                    visible: String(modelData.icon || "").length > 0
                    anchors.centerIn: parent; width: 17; height: 17; icon: modelData.icon
                  }
                  G {
                    visible: !appRowGlyph.visible
                    anchors.centerIn: parent
                    text: modelData.glyph || "󰀻"
                    font.pixelSize: 15
                  }
                  MouseArea {
                    id: trayChip
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.showTip(root.appRowTip(modelData), parent)
                    onExited: root.hideTip(parent)
                    onPressed: function(mouse) {
                      if (mouse.button !== Qt.RightButton) return
                      if (modelData.kind === "app") root.openWindowMenu(modelData)
                      else if (modelData.trayItem) root.openTrayMenu(modelData.trayItem)
                      else return
                      mouse.accepted = true
                    }
                    onClicked: function(mouse) {
                      if (mouse.button === Qt.RightButton) { mouse.accepted = true; return }
                      if (modelData.kind === "app") {
                        if (mouse.button === Qt.LeftButton) root.activateRunningApp(modelData)
                        else if (mouse.button === Qt.MiddleButton) root.closeRunningApp(modelData)
                      } else {
                        root.pressTrayItem(modelData.trayItem, mouse.button)
                      }
                    }
                  }
                }
              }
              Rectangle {
                visible: root.trayOverflow > 0
                width: 28; height: 28; radius: 8
                color: overflowMouse.containsMouse ? root.chip : "transparent"
                T { anchors.centerIn: parent; text: "+" + root.trayOverflow; font.pixelSize: 10 }
                MouseArea {
                  id: overflowMouse
                  anchors.fill: parent; hoverEnabled: true
                  onEntered: root.showTip("More apps", parent)
                  onExited: root.hideTip(parent)
                }
              }
            }
          }
        }
        // ================= Page 2: quick launch + system glance =================
        Row {
          x: 0; y: 16; width: parent.width
          spacing: 14
          leftPadding: (parent.width - (7 * 40 + 6 * 14)) / 2
          opacity: view.card2 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          Repeater {
            model: [
              { g: "󰹑", n: "Screenshot", c: ["omarchy", "capture", "screenshot"] },
              { g: "󰈊", n: "Color picker", c: ["hyprpicker", "-a"] },
              { g: "󰅌", n: "Clipboard history", section: "clipboard" },
              { g: "󰞅", n: "Emoji picker", c: ["omarchy", "menu", "emoji"] },
              { g: "󰊄", n: "Copy text from screen", c: ["omarchy", "capture", "text"] },
              { g: "󰌾", n: "Lock screen", c: ["omarchy", "system", "lock"] },
              { g: "󰍔", n: "Peek desktop", peek: true }
            ]
            delegate: RoundChip {
              required property var modelData
              box: 40
              glyphSize: 18
              glyph: modelData.g
              tip: modelData.n
              onHit: modelData.peek ? root.togglePeekDesktop()
                : (modelData.section ? root.toggleSettingsMenu(modelData.section) : root.launch(modelData.c))
            }
          }
        }

        // System glance: CPU sparkline, memory bar, network rates.
        Row {
          x: 18; y: 72; width: parent.width - 36; height: 52
          spacing: 14
          opacity: view.card2 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

          Item {
            width: (parent.width - 28) / 3; height: parent.height
            T { text: "CPU"; font.pixelSize: 10 }
            T { anchors.right: parent.right; text: Math.round(root.cpuNow * 100) + "%"; color: root.fg; font.pixelSize: 11; font.bold: true }
            Row {
              anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
              height: 32
              spacing: 1
              Repeater {
                model: root.histLen
                delegate: Rectangle {
                  required property int index
                  readonly property real v: {
                    var i = index - (root.histLen - root.cpuHist.length)
                    return i >= 0 ? root.cpuHist[i] : 0
                  }
                  width: (parent.width - (root.histLen - 1)) / root.histLen
                  height: Math.max(2, v * 32)
                  anchors.bottom: parent.bottom
                  radius: 1
                  color: v > 0.8 ? root.urgent : root.accent
                  opacity: v > 0 ? 1 : 0.25
                }
              }
            }
          }

          Item {
            width: (parent.width - 28) / 3; height: parent.height
            T { text: "RAM"; font.pixelSize: 10 }
            T { anchors.right: parent.right; text: root.memNow + "%"; color: root.fg; font.pixelSize: 11; font.bold: true }
            Rectangle {
              anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 12 }
              height: 8; radius: 4; color: root.chip
              Rectangle {
                height: parent.height; radius: 4
                color: root.memNow > 85 ? root.urgent : root.accent
                width: parent.width * root.memNow / 100
                Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
              }
            }
          }

          Item {
            width: (parent.width - 28) / 3; height: parent.height
            T { text: "NET"; font.pixelSize: 10 }
            Column {
              anchors { right: parent.right; bottom: parent.bottom }
              spacing: 3
              T { anchors.right: parent.right; text: "↓ " + root.rate(root.rxRate); color: root.fg; font.pixelSize: 11 }
              T { anchors.right: parent.right; text: "↑ " + root.rate(root.txRate); font.pixelSize: 11 }
            }
          }
        }

        // Storage: every filesystem on the machine, mounted ones first.
        Item {
          opacity: view.card2 ? 1 : 0
          visible: opacity > 0 && root.driveRows.length > 0
          x: 18; y: 128; width: parent.width - 36; height: visible ? 14 : 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          T {
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("storage.title").toUpperCase()
            font.pixelSize: 9
          }
          T {
            visible: root.driveRows.length > root.drivesShown
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: strings.t("storage.more").arg(root.driveRows.length - root.drivesShown)
            font.pixelSize: 9
          }
        }
        Column {
          opacity: view.card2 ? 1 : 0
          visible: opacity > 0 && root.driveRows.length > 0
          enabled: view.card2
          x: 18; y: 146; width: parent.width - 36
          spacing: 4
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          Repeater {
            model: root.driveRows.slice(0, root.drivesShown)
            delegate: Item {
              required property var modelData
              width: parent.width; height: 36
              G {
                anchors { left: parent.left; top: parent.top }
                text: root.storageGlyph(modelData)
                color: modelData.mounted ? root.fg : root.dim
                font.pixelSize: 13
              }
              T {
                x: 22; y: 0; width: parent.width - 22 - 130
                text: modelData.mounted ? modelData.mount : modelData.name
                elide: Text.ElideRight
                color: modelData.mounted ? root.fg : root.dim
                font.pixelSize: 10; font.bold: modelData.mounted
              }
              T {
                anchors { right: parent.right; top: parent.top }
                text: root.storageRight(modelData)
                color: root.fg; font.pixelSize: 10
              }
              Rectangle {
                x: 22; y: 17; width: parent.width - 22; height: 5; radius: 2.5
                color: root.chip
                Rectangle {
                  height: parent.height; radius: 2.5
                  width: parent.width * (modelData.pct !== null && modelData.pct !== undefined ? modelData.pct / 100 : 0)
                  color: modelData.pct !== null && modelData.pct >= 85 ? root.urgent : root.accent
                  Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                }
              }
              T {
                x: 22; y: 25; width: parent.width - 22
                text: root.storageDetail(modelData)
                elide: Text.ElideRight
                font.pixelSize: 9
              }
              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: modelData.mounted ? Qt.PointingHandCursor : Qt.ArrowCursor
                onEntered: root.showTip(root.storageTip(modelData), parent)
                onExited: root.hideTip(parent)
                onClicked: if (modelData.mounted && modelData.mount)
                  Quickshell.execDetached(["xdg-open", modelData.mount])
              }
            }
          }
        }

        // Opacity: drag or scroll to change how see-through the pill is; the
        // value updates live and is saved once the adjustment settles.
        Row {
          x: 18; y: 134 + root.drivesShift; width: parent.width - 36; height: 20
          spacing: 10
          opacity: view.card2 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          T { id: opLabel; anchors.verticalCenter: parent.verticalCenter; text: "Opacity"; font.pixelSize: 10 }
          Item {
            id: opTrack
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - opLabel.width - opValue.width - 20; height: 20
            readonly property real lo: 0.3
            readonly property real frac: (root.bodyOpacity - lo) / (1 - lo)
            Rectangle {
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
              height: 4; radius: 2; color: root.chip
              Rectangle { width: parent.width * Math.max(0, Math.min(1, opTrack.frac)); height: parent.height; radius: 2; color: root.fg }
            }
            Rectangle {
              x: opTrack.width * Math.max(0, Math.min(1, opTrack.frac)) - width / 2
              anchors.verticalCenter: parent.verticalCenter
              width: 12; height: 12; radius: 6; color: root.fg
              scale: opMouse.pressed ? 1.15 : 1
              Behavior on scale { NumberAnimation { duration: Style.duration(80) } }
            }
            MouseArea {
              id: opMouse
              anchors.fill: parent
              hoverEnabled: true
              function setFrom(mx) {
                var f = Math.max(0, Math.min(1, mx / opTrack.width))
                root.dragOpacity = opTrack.lo + f * (1 - opTrack.lo)
              }
              onEntered: root.showTip("Pill opacity", opTrack)
              onExited: root.hideTip(opTrack)
              onPressed: function(m) { opacitySave.stop(); setFrom(m.x) }
              onPositionChanged: function(m) { if (pressed) setFrom(m.x) }
              onReleased: if (root.dragOpacity >= 0) root.saveOpacity(root.dragOpacity)
              onCanceled: if (root.dragOpacity >= 0) root.saveOpacity(root.dragOpacity)
            }
          }
          T { id: opValue; anchors.verticalCenter: parent.verticalCenter; width: 30; horizontalAlignment: Text.AlignRight; text: Math.round(root.bodyOpacity * 100) + "%"; color: root.fg; font.pixelSize: 11 }
          WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            orientation: Qt.Vertical
            onWheel: function(event) {
              var dy = event.angleDelta.y
              if (dy === 0) return
              event.accepted = true
              root.nudgeOpacity(dy > 0 ? 1 : -1)
            }
          }
        }

        // ---- Hidden settings menu, outside the page carousel.
        Item {
          id: settingsMenuRoot
          x: 0; y: 0; width: parent.width; height: parent.height
          opacity: root.settingsMenuOpen ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

          Item {
            x: 18; y: 14; width: parent.width - 36; height: 34
            G {
              id: settingsGlyphText
              anchors { left: parent.left; verticalCenter: parent.verticalCenter }
              text: root.settingsGlyph
              font.pixelSize: 23
            }
            Row {
              id: settingsHeaderActions
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              spacing: 10
              T {
                visible: root.settingsFocus === "battery"
                text: root.batteryPresent ? Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%" : "—"
                color: root.fg; font.pixelSize: 22; font.bold: true
                anchors.verticalCenter: parent.verticalCenter
              }
              Ui.ToggleSwitch {
                visible: root.settingsFocus === "wifi" ? root.wifiTogglable
                  : (root.settingsFocus === "bluetooth" ? root.btAdapter !== null
                    : root.settingsFocus === "overlay")
                anchors.verticalCenter: parent.verticalCenter
                checked: root.settingsFocus === "wifi"
                  ? (root.wifiTogglable && Networking.wifiEnabled)
                  : (root.settingsFocus === "bluetooth"
                    ? (root.btAdapter !== null && root.btAdapter.enabled)
                    : root.overlayEnabled)
                onToggled: {
                  if (root.settingsFocus === "wifi") root.toggleWifiRadio()
                  else if (root.settingsFocus === "bluetooth") root.toggleBluetoothRadio()
                  else if (root.settingsFocus === "overlay") root.toggleSeasonalOverlay()
                }
                foreground: root.fg; accent: root.accent
                trackHeight: 20
              }
              IconBtn {
                visible: root.settingsFocus === "weather" || root.settingsFocus === "clocks"
                  || root.settingsFocus === "agents" || root.settingsFocus === "notifications"
                  || root.settingsFocus === "clipboard"
                glyph: "󰑓"; box: 24; ink: root.dim
                tip: strings.t("menu.refresh")
                anchors.verticalCenter: parent.verticalCenter
                onHit: {
                  if (root.settingsFocus === "weather") root.refreshWeather(true)
                  else if (root.settingsFocus === "agents") root.refreshAgents()
                  else if (root.settingsFocus === "notifications") {
                    notifHistoryFile.reload()
                    notifArchiveFile.reload()
                  }
                  else if (root.settingsFocus === "clipboard") clipHistoryFile.reload()
                  else root.refreshStatus()
                }
              }
              IconBtn { glyph: "󰅖"; box: 24; ink: root.dim; anchors.verticalCenter: parent.verticalCenter; onHit: root.closeSettingsMenu() }
            }
            Column {
              anchors {
                left: settingsGlyphText.right; leftMargin: 10
                right: settingsHeaderActions.left; rightMargin: 12
                verticalCenter: parent.verticalCenter
              }
              spacing: 2
              T { width: parent.width; text: root.settingsTitle; elide: Text.ElideRight; color: root.fg; font.pixelSize: 13; font.bold: true }
              T { width: parent.width; text: root.settingsStatus; elide: Text.ElideRight; font.pixelSize: 10 }
            }
          }

          // ---- Battery section: level, readings, 24-hour chart, profiles.
          Rectangle {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 56; width: parent.width - 36; height: 6; radius: 3
            color: root.chip
            Rectangle {
              width: parent.width * root.batteryFraction; height: parent.height; radius: 3
              color: root.batteryFraction <= 0.15 ? root.urgent : root.accent
              Behavior on width { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
            }
          }
          Row {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 74; width: parent.width - 36; height: 26
            spacing: 12
            Repeater {
              model: [
                { label: strings.t("battery.size"), value: root.batteryReading("size") || "—" },
                { label: strings.t("battery.health"), value: root.batteryReading("health") || "—" },
                { label: UPower.onBattery ? strings.t("battery.timeLeft") : strings.t("battery.timeToFull"), value: root.batteryReading("time") || "—" }
              ]
              delegate: Column {
                required property var modelData
                width: (parent.width - 24) / 3
                spacing: 3
                T { width: parent.width; text: modelData.label; font.pixelSize: 9; elide: Text.ElideRight }
                T { width: parent.width; text: modelData.value; color: root.fg; font.pixelSize: 12; elide: Text.ElideRight }
              }
            }
          }
          Item {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 108; width: parent.width - 36; height: 12
            T { anchors.verticalCenter: parent.verticalCenter; text: strings.t("battery.history").toUpperCase(); font.pixelSize: 8 }
            T {
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              text: strings.t("battery.usage24h")
                .arg(Commons.I18n.formatNumber(Math.floor(root.batteryHistory.screen / 3600)))
                .arg(Commons.I18n.formatNumber(Math.floor((root.batteryHistory.screen % 3600) / 60)))
                .arg(Commons.I18n.formatNumber(Math.round(root.batteryHistory.used)))
              font.pixelSize: 9
            }
          }
          Item {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 124; width: parent.width - 36; height: 50
            Rectangle {
              anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
              height: 1
              color: root.dim; opacity: 0.18
            }
            Row {
              id: batteryChartRow
              anchors.fill: parent
              spacing: 2
              Repeater {
                model: root.batteryHistory.columns
                delegate: Item {
                  required property var modelData
                  width: (batteryChartRow.width - 46) / 24
                  height: batteryChartRow.height
                  Rectangle {
                    visible: modelData.level >= 0
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: modelData.level >= 0 ? Math.max(2, parent.height * modelData.level / 100) : 0
                    radius: 1
                    color: root.fg; opacity: 0.85
                  }
                }
              }
            }
          }
          T {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 184; text: strings.t("battery.powerProfile").toUpperCase(); font.pixelSize: 8
          }
          Row {
            opacity: root.settingsFocus === "battery" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 196; width: parent.width - 36; height: 20
            spacing: 6
            Repeater {
              model: root.powerProfiles
              delegate: Rectangle {
                required property string modelData
                width: (parent.width - 12) / Math.max(1, root.powerProfiles.length)
                height: 20
                radius: 3
                color: root.activePowerProfile === modelData ? root.chip : "transparent"
                border.width: 1
                border.color: root.activePowerProfile === modelData ? root.dim : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  anchors.centerIn: parent
                  text: modelData === "power-saver" ? strings.t("battery.profilePowerSaver")
                    : (modelData === "balanced" ? strings.t("battery.profileBalanced")
                    : (modelData === "performance" ? strings.t("battery.profilePerformance")
                    : modelData.charAt(0).toUpperCase() + modelData.slice(1)))
                  color: root.fg; font.pixelSize: 9
                }
                MouseArea { anchors.fill: parent; onClicked: root.setPowerProfile(modelData) }
              }
            }
          }

          // ---- Accessories: the charge left in a headset, mouse or keyboard.
          T {
            opacity: root.settingsFocus === "battery" && root.accessoryCount > 0 ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 222; text: strings.t("battery.accessories").toUpperCase(); font.pixelSize: 8
          }
          Row {
            opacity: root.settingsFocus === "battery" && root.accessoryCount > 0 ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 234; width: parent.width - 36; height: 22
            spacing: 6
            Repeater {
              model: root.accessoryDevices.slice(0, 3)
              delegate: Rectangle {
                required property var modelData
                readonly property int pct: root.accessoryPercent(modelData)
                width: (parent.width - 6 * (root.accessoryCount - 1)) / Math.max(1, root.accessoryCount)
                height: 22; radius: 6
                color: root.chip
                G {
                  id: accessoryGlyphText
                  anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                  text: root.accessoryGlyph(modelData.type)
                  font.pixelSize: 12
                }
                T {
                  id: accessoryPct
                  anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                  text: pct + "%"
                  color: root.fg; font.pixelSize: 10; font.bold: true
                }
                T {
                  anchors {
                    left: accessoryGlyphText.right; leftMargin: 5
                    right: accessoryPct.left; rightMargin: 4
                    verticalCenter: parent.verticalCenter
                  }
                  text: root.accessoryName(modelData)
                  elide: Text.ElideRight
                  font.pixelSize: 9
                }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.showTip(root.accessoryName(modelData) + " · " + pct + "%", parent)
                  onExited: root.hideTip(parent)
                }
              }
            }
          }

          // ---- Wi-Fi section: wired interfaces first, then nearby and saved
          //      networks, connected first.
          Column {
            opacity: root.settingsFocus === "wifi" && !root.wifiPromptOpen ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 2
            Item {
              visible: root.wiredRows.length > 0
              width: parent.width; height: visible ? 16 : 0
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("wifi.ethernet").toUpperCase()
                font.pixelSize: 9
              }
              Rectangle {
                visible: root.wiredRows.length > 0
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 112; height: 16; radius: 8
                color: root.preferWired ? root.chip : "transparent"
                border.color: root.preferWired ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.45)
                border.width: 1
                T {
                  anchors.centerIn: parent
                  text: (root.preferWired ? "✓ " : "") + strings.t("wifi.preferWired")
                  color: root.preferWired ? root.fg : root.dim
                  font.pixelSize: 9
                }
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  onEntered: root.showTip(strings.t("wifi.preferWired"), parent)
                  onExited: root.hideTip(parent)
                  onClicked: root.togglePreferWired()
                }
              }
            }
            Repeater {
              model: root.wiredRows
              delegate: MenuRow {
                required property var modelData
                rowData: modelData
                showMenu: false
                glyph: "󰈀"
                name: (modelData.isDefault ? "★ " : "") + modelData.name
                connected: modelData.connected
                detail: root.wiredDetail(modelData)
              }
            }
            Item {
              visible: root.wiredRows.length > 0
              width: parent.width; height: visible ? 6 : 0
            }
            Item {
              width: parent.width; height: 16
              T { anchors.verticalCenter: parent.verticalCenter; text: strings.t("wifi.networks"); font.pixelSize: 9 }
              T {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.wifiNetworkRows.length > 0 ? strings.t("wifi.available").arg(root.wifiNetworkRows.length) : ""
                font.pixelSize: 9
              }
            }
            ListFlickable {
              id: wifiList
              width: parent.width
              height: Math.min(wifiColumn.implicitHeight, root.maxCardH - 54 - 16 - 8)
              contentHeight: wifiColumn.implicitHeight
              Column {
                id: wifiColumn
                width: wifiList.width
                spacing: 2
                Repeater {
                  model: root.wifiNetworkRows
                  delegate: MenuRow {
                    required property var modelData
                    rowData: modelData
                    glyph: root.wifiSignalGlyph(modelData.signal)
                    name: (modelData.isDefault ? "★ " : "") + modelData.ssid
                    connected: modelData.connected
                    detail: root.wifiRowDetail(modelData)
                    onActivated: root.pressWifiRow(modelData)
                    onMenu: {
                      var p = mapToItem(settingsMenuRoot, 0, 0)
                      root.openSettingsContext("wifi", modelData, p.x, p.y)
                    }
                  }
                }
              }
            }
            T {
              width: parent.width
              visible: root.wifiNetworkRows.length === 0
              text: !root.wifiTogglable ? strings.t("wifi.unavailable")
                : !Networking.wifiEnabled ? strings.t("wifi.turnOnToScan")
                : strings.t("wifi.none")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
            Item {
              visible: root.tailscaleInfo && root.tailscaleInfo.present
              width: parent.width; height: visible ? 25 : 0
              MenuRow {
                width: parent.width; height: 25
                rowData: root.tailscaleInfo
                showMenu: false
                glyph: "󰖂"
                name: strings.t("wifi.tailscale")
                connected: !!(root.tailscaleInfo.running && root.tailscaleInfo.online)
                detail: root.tailscaleDetail()
                onActivated: root.toggleTailscale()
              }
            }
          }
          // ---- Passphrase form for a new secured network. It replaces the list
          //      inside the same card, so the island keeps its shape.
          Column {
            opacity: root.settingsFocus === "wifi" && root.wifiPromptOpen ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 7
            T {
              width: parent.width
              text: strings.t("wifi.connectTitle").arg(root.wifiPromptSsid)
              elide: Text.ElideRight
              color: root.fg; font.pixelSize: 12; font.weight: Font.DemiBold
            }
            T { visible: root.wifiPromptEnterprise; text: strings.t("wifi.username"); font.pixelSize: 9 }
            Rectangle {
              visible: root.wifiPromptEnterprise
              width: parent.width; height: 28; radius: 7; color: root.chip
              TextInput {
                id: wifiIdentityInput
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.fg; font.family: Style.font.family; font.pixelSize: 11
                selectByMouse: true; clip: true
                enabled: !root.wifiPromptBusy
                text: root.wifiPromptIdentity
                onTextChanged: root.wifiPromptIdentity = text
                onAccepted: if (wifiPasswordInput) wifiPasswordInput.forceActiveFocus()
                Keys.onEscapePressed: root.closeWifiPrompt()
              }
            }
            T { text: strings.t("wifi.password"); font.pixelSize: 9 }
            Rectangle {
              width: parent.width; height: 28; radius: 7; color: root.chip
              TextInput {
                id: wifiPasswordInput
                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                color: root.fg; font.family: Style.font.family; font.pixelSize: 11
                selectByMouse: true; clip: true
                enabled: !root.wifiPromptBusy
                echoMode: TextInput.Password
                text: root.wifiPromptPassword
                onTextChanged: root.wifiPromptPassword = text
                onAccepted: root.submitWifiPrompt()
                Keys.onEscapePressed: root.closeWifiPrompt()
              }
            }
            T {
              width: parent.width
              visible: root.wifiPromptError !== ""
              text: root.wifiPromptError
              wrapMode: Text.WordWrap
              color: root.urgent; font.pixelSize: 9
            }
            Item {
              width: parent.width; height: 28
              Row {
                anchors.right: parent.right
                spacing: 8
                Rectangle {
                  width: 84; height: 28; radius: 7
                  color: wifiCancelMouse.containsMouse ? root.chip : "transparent"
                  border.width: 1
                  border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.16)
                  T { anchors.centerIn: parent; text: strings.t("wifi.cancel"); font.pixelSize: 11 }
                  MouseArea {
                    id: wifiCancelMouse
                    anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeWifiPrompt()
                  }
                }
                Rectangle {
                  width: 92; height: 28; radius: 7
                  color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b,
                    root.wifiPromptBusy ? 0.35 : (wifiConnectMouse.containsMouse ? 0.9 : 0.75))
                  T {
                    anchors.centerIn: parent
                    text: root.wifiPromptBusy ? strings.t("wifi.connecting") : strings.t("wifi.connect")
                    color: Qt.rgba(0, 0, 0, 0.9)
                    font.pixelSize: 11; font.weight: Font.DemiBold
                  }
                  MouseArea {
                    id: wifiConnectMouse
                    anchors.fill: parent; hoverEnabled: true
                    enabled: !root.wifiPromptBusy
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.submitWifiPrompt()
                  }
                }
              }
            }
          }

          // ---- Bluetooth section: connected, paired and discovered devices.
          Column {
            opacity: root.settingsFocus === "bluetooth" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 2
            Item {
              width: parent.width; height: 16
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: root.btAdapter && root.btAdapter.discovering ? strings.t("bluetooth.scanning") : strings.t("bluetooth.paired")
                font.pixelSize: 9
              }
              T {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.bluetoothRows.length > 0 ? strings.t("bluetooth.available").arg(root.bluetoothRows.length) : ""
                font.pixelSize: 9
              }
            }
            ListFlickable {
              id: btList
              width: parent.width
              height: Math.min(btColumn.implicitHeight, root.maxCardH - 54 - 16 - 8)
              contentHeight: btColumn.implicitHeight
              Column {
                id: btColumn
                width: btList.width
                spacing: 2
                Repeater {
                  model: root.bluetoothRows
                  delegate: MenuRow {
                    required property var modelData
                    rowData: modelData
                    glyph: modelData.glyph || (modelData.connected ? "󰂱" : "󰂯")
                    name: modelData.name
                    connected: modelData.connected
                    detail: (modelData.pinned ? "★ · " : "") + (modelData.connected
                      ? (modelData.battery >= 0
                        ? Commons.I18n.formatNumber(Math.round(modelData.battery * 100)) + "%"
                        : strings.t("bluetooth.connected"))
                      : (modelData.known ? strings.t("bluetooth.saved") : strings.t("bluetooth.availableOne")))
                    onActivated: root.pressBluetoothRow(modelData)
                    onMenu: {
                      var p = mapToItem(settingsMenuRoot, 0, 0)
                      root.openSettingsContext("bluetooth", modelData, p.x, p.y)
                    }
                  }
                }
              }
            }
            T {
              width: parent.width
              visible: root.bluetoothRows.length === 0
              text: !root.btAdapter ? strings.t("bluetooth.noAdapter")
                : !root.btAdapter.enabled ? strings.t("bluetooth.turnOnToScan")
                : strings.t("bluetooth.none")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // ---- Weather section: current conditions and the next days.
          Column {
            opacity: root.settingsFocus === "weather" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 12

            Row {
              width: parent.width; height: 56; spacing: 12
              G {
                anchors.verticalCenter: parent.verticalCenter
                text: root.weatherReport ? root.weatherReport.glyph : "󰖐"
                color: root.weatherReport ? root.accent : root.dim
                font.pixelSize: 40
              }
              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 64
                spacing: 1
                T {
                  text: root.weatherReport ? root.weatherReport.temp : "—"
                  color: root.fg; font.pixelSize: 28; font.bold: true
                }
                T {
                  width: parent.width
                  text: root.weatherReport ? root.weatherReport.condition : strings.t("weather.updating")
                  elide: Text.ElideRight
                  color: root.fg; font.pixelSize: 12
                }
                T {
                  width: parent.width
                  text: root.weatherReport && root.weatherReport.location !== ""
                    ? root.weatherReport.location : strings.t("weather.local")
                  elide: Text.ElideRight
                  font.pixelSize: 9
                }
              }
            }

            Row {
              width: parent.width; height: 28; spacing: 8
              Repeater {
                model: root.weatherDetails
                delegate: Column {
                  required property var modelData
                  width: (parent.width - 24) / 4
                  spacing: 2
                  T { width: parent.width; text: modelData.label; font.pixelSize: 8; elide: Text.ElideRight }
                  T { width: parent.width; text: modelData.value; color: root.fg; font.pixelSize: 11; elide: Text.ElideRight }
                }
              }
            }

            Item {
              width: parent.width; height: 12
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("weather.forecast").toUpperCase(); font.pixelSize: 8
              }
              T {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: root.weatherLoading
                text: strings.t("weather.updating"); font.pixelSize: 9
              }
            }

            Row {
              width: parent.width; height: 46; spacing: 8
              Repeater {
                model: root.weatherDays
                delegate: Column {
                  required property var modelData
                  width: (parent.width - 16) / 3
                  spacing: 1
                  T {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.label; font.pixelSize: 9
                  }
                  G {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.glyph; font.pixelSize: 18
                  }
                  T {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.high + " / " + modelData.low
                    color: root.fg; font.pixelSize: 10
                  }
                }
              }
            }

            T {
              width: parent.width
              visible: root.weatherError !== ""
              text: root.weatherError
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // ---- World clock section: home on top, then every configured zone.
          Column {
            opacity: root.settingsFocus === "clocks" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 2

            Item {
              width: parent.width; height: 16
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("clocks.cities").toUpperCase(); font.pixelSize: 9
              }
              T {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.clockZones.length + ""; font.pixelSize: 9
              }
            }

            ListFlickable {
              id: clockList
              width: parent.width
              height: Math.min(clockColumn.implicitHeight, root.maxCardH - 54 - 16 - 8)
              contentHeight: clockColumn.implicitHeight
              Column {
                id: clockColumn
                width: clockList.width
                spacing: 2
                Repeater {
                  model: root.clockRows
                  delegate: Item {
                    required property var modelData
                    width: parent.width; height: 38
                    G {
                      id: clockDayGlyph
                      anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                      text: modelData.day ? "󰖙" : "󰖔"
                      color: modelData.day ? root.accent : root.dim
                      font.pixelSize: 14
                    }
                    Column {
                      anchors {
                        left: clockDayGlyph.right; leftMargin: 10
                        right: clockTime.left; rightMargin: 10
                        verticalCenter: parent.verticalCenter
                      }
                      spacing: 1
                      T {
                        width: parent.width
                        text: modelData.label
                        elide: Text.ElideRight
                        color: root.fg; font.pixelSize: 11; font.bold: true
                      }
                      T {
                        width: parent.width
                        text: modelData.sub
                        elide: Text.ElideRight
                        font.pixelSize: 8
                      }
                    }
                    Column {
                      id: clockTime
                      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                      width: 74
                      spacing: 1
                      T {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: modelData.time
                        color: root.fg; font.pixelSize: 16; font.bold: true
                      }
                      T {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: modelData.offset
                        visible: modelData.offset !== ""
                        font.pixelSize: 8
                      }
                    }
                  }
                }
              }
            }

            T {
              width: parent.width
              visible: root.clockZones.length === 0
              text: strings.t("clocks.empty")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // ---- AI usage section: the stock collector's records, compact.
          Column {
            opacity: root.settingsFocus === "agents" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 3

            Item {
              width: parent.width; height: 18
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("agents.header").toUpperCase(); font.pixelSize: 10
              }
              T {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: IslandMenus.formatTokens(IslandMenus.totalToday(root.agentRows)) + " " + strings.t("agents.today")
                font.pixelSize: 10
              }
            }

            ListFlickable {
              id: agentList
              width: parent.width
              height: Math.min(agentColumn.implicitHeight, root.maxCardH - 54 - 16 - 8)
              contentHeight: agentColumn.implicitHeight
              Column {
                id: agentColumn
                width: agentList.width
                spacing: 2
                Repeater {
                  model: root.settingsMenuOpen && root.settingsFocus === "agents" ? root.agentRows : []
                  delegate: Item {
                    required property var modelData
                    width: parent.width; height: modelData.limits.length > 0 ? 60 : 48
                    T {
                      anchors { left: parent.left; top: parent.top }
                      width: parent.width - 100
                      text: modelData.name
                      elide: Text.ElideRight
                      color: root.fg; font.pixelSize: 12; font.bold: true
                    }
                    T {
                      anchors { right: parent.right; top: parent.top }
                      text: modelData.todayText
                      color: root.fg; font.pixelSize: 10
                    }
                    T {
                      anchors { left: parent.left; top: parent.top; topMargin: 18 }
                      width: parent.width - 100
                      text: modelData.status !== "" ? modelData.status
                        : (modelData.tier !== "" ? modelData.tier : strings.t("agents.noLimits"))
                      elide: Text.ElideRight
                      font.pixelSize: 9
                    }
                    Column {
                      anchors { right: parent.right; top: parent.top; topMargin: 19 }
                      width: 92
                      spacing: 2
                      visible: modelData.limits.length > 0
                      T {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        text: modelData.limitLabel + " "
                          + Math.round(modelData.limitPercent * 100) + "%"
                        color: modelData.limitPercent >= 0.9 ? root.urgent : root.dim
                        font.pixelSize: 9
                      }
                      Rectangle {
                        width: parent.width; height: 4; radius: 2; color: root.chip
                        Rectangle {
                          width: parent.width * IslandMenus.clamp01(modelData.limitPercent)
                          height: parent.height; radius: 2
                          color: modelData.limitPercent >= 0.9 ? root.urgent : root.accent
                        }
                      }
                      T {
                        width: parent.width
                        horizontalAlignment: Text.AlignRight
                        visible: IslandMenus.formatResetAt(modelData.limitResetAt, clock.date.getTime()) !== ""
                        text: IslandMenus.formatResetAt(modelData.limitResetAt, clock.date.getTime())
                        font.pixelSize: 9
                        elide: Text.ElideRight
                      }
                    }
                    T {
                      anchors { right: parent.right; top: parent.top; topMargin: 19 }
                      visible: modelData.limits.length === 0 && modelData.balanceText !== ""
                      text: modelData.balanceText + " " + strings.t("agents.left")
                      color: root.fg; font.pixelSize: 10
                    }
                    T {
                      anchors { right: parent.right; top: parent.top; topMargin: 19 }
                      visible: modelData.limits.length === 0 && modelData.balanceText === ""
                        && modelData.spendText !== ""
                      text: modelData.spendText
                      color: root.fg; font.pixelSize: 10
                    }
                  }
                }
              }
            }

            T {
              width: parent.width
              visible: root.agentRows.length === 0
              text: root.agentsLoading ? strings.t("agents.reading") : strings.t("agents.empty")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // ---- Notification history: recent notifications, newest first.
          //      Clicking a row opens the app it came from.
          Column {
            opacity: root.settingsFocus === "notifications" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 3

            Item {
              width: parent.width; height: 18
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("notifications.recent").toUpperCase(); font.pixelSize: 10
              }
              Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 10
                T {
                  anchors.verticalCenter: parent.verticalCenter
                  text: strings.t("notifications.openHint")
                  font.pixelSize: 9
                }
                T {
                  visible: root.notificationEntries.length > 0
                  anchors.verticalCenter: parent.verticalCenter
                  text: strings.t("notifications.clearAll")
                  color: notifClearMouse.containsMouse ? root.urgent : root.dim
                  font.pixelSize: 9; font.bold: true
                  MouseArea {
                    id: notifClearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearNotificationHistory()
                  }
                }
              }
            }

            ListFlickable {
              id: notifList
              width: parent.width
              height: Math.min(notifColumn.implicitHeight, root.maxCardH - 54 - 16 - 8)
              contentHeight: notifColumn.implicitHeight
              Column {
                id: notifColumn
                width: notifList.width
                spacing: 2
                Repeater {
                  model: root.settingsMenuOpen && root.settingsFocus === "notifications" ? root.notificationEntries : []
                  delegate: Item {
                    required property var modelData
                    required property int index
                    width: parent.width; height: 44
                    Rectangle {
                      anchors.fill: parent
                      radius: 6
                      color: (notifRowMouse.containsMouse || root.notifNavIndex === index) ? root.chip : "transparent"
                    }
                    Rectangle {
                      x: 4; width: 30; height: 30; radius: 8
                      anchors.verticalCenter: parent.verticalCenter
                      color: root.chip
                      Image {
                        id: notifRowIcon
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: root.notificationRowIcon(modelData)
                        sourceSize: Qt.size(40, 40)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: status === Image.Ready && String(source || "").length > 0
                      }
                      T {
                        anchors.centerIn: parent
                        visible: !notifRowIcon.visible
                        text: String(modelData.glyph || "") !== ""
                          ? String(modelData.glyph)
                          : String(modelData.app || modelData.source || "?").charAt(0).toUpperCase()
                        color: root.fg; font.pixelSize: 13; font.bold: true
                      }
                    }
                    Column {
                      x: 44; width: parent.width - 84
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: 1
                      Item {
                        width: parent.width; height: 11
                        T {
                          anchors.left: parent.left
                          width: parent.width - 44
                          text: String(modelData.app || modelData.source || "")
                          elide: Text.ElideRight
                          font.pixelSize: 9; font.bold: true
                        }
                        T {
                          anchors.right: parent.right
                          text: NotificationModel.relativeTime(modelData.ts, clock.date.getTime() / 1000)
                          font.pixelSize: 9
                        }
                      }
                      T {
                        width: parent.width
                        text: modelData.summary
                        elide: Text.ElideRight
                        color: modelData.urgency >= 2 ? root.urgent : root.fg
                        font.pixelSize: 11; font.bold: true
                      }
                      T {
                        width: parent.width
                        visible: String(modelData.body || "") !== ""
                        text: modelData.body
                        elide: Text.ElideRight
                        font.pixelSize: 10
                      }
                    }
                    MouseArea {
                      id: notifRowMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: root.notifNavIndex = index
                      onClicked: root.activateNotification(modelData)
                    }
                    Item {
                      width: 24; height: parent.height
                      anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                      G {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: notifDelMouse.containsMouse ? root.urgent : root.dim
                        font.pixelSize: 13
                      }
                      MouseArea {
                        id: notifDelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.showTip(strings.t("notifications.delete"), parent)
                        onExited: root.hideTip(parent)
                        onClicked: root.hideNotification(modelData)
                      }
                    }
                  }
                }
              }
            }

            T {
              width: parent.width
              visible: root.notificationEntries.length === 0
              text: root.notifHiddenKeys.length > 0
                ? strings.t("notifications.cleared") : strings.t("notifications.empty")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // ---- Clipboard history: the plugin's archive, newest first.
          //      The search field filters it; click (or Enter) copies again.
          Column {
            opacity: root.settingsFocus === "clipboard" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 3

            Item {
              width: parent.width; height: 18
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("notifications.recent").toUpperCase(); font.pixelSize: 10
              }
              T {
                anchors { right: clipPurgeChip.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: root.clipboardEntries.length > 0
                  ? strings.tn("clipboard.count", root.clipboardEntries.length).arg(root.clipboardEntries.length) : ""
                font.pixelSize: 9
              }
              Rectangle {
                id: clipPurgeChip
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: clipPurgeLabel.implicitWidth + 16; height: 18; radius: 9
                color: root.clipPurgeArmed ? root.urgent : root.chip
                opacity: (root.clipPurgeArmed || root.clipPurgeCandidates().length > 0) ? 1 : 0.45
                T {
                  id: clipPurgeLabel
                  anchors.centerIn: parent
                  text: root.clipPurgeLabel()
                  color: root.clipPurgeArmed ? "#FFFFFF" : root.fg
                  font.pixelSize: 9; font.bold: root.clipPurgeArmed
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.purgeOldClipboard()
                }
              }
            }
            Rectangle {
              width: parent.width; height: 28; radius: 8; color: root.chip
              T {
                visible: clipSearchInput.text === "" && !clipSearchInput.activeFocus
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                text: strings.t("clipboard.search")
                color: root.dim; font.pixelSize: 11
              }
              TextInput {
                id: clipSearchInput
                anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                color: root.fg
                font.family: Style.font.family
                font.pixelSize: 11
                clip: true
                onTextChanged: { root.clipQuery = text; root.clipNavIndex = -1 }
                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Down) { root.clipNavMove(1); event.accepted = true }
                  else if (event.key === Qt.Key_Up) { root.clipNavMove(-1); event.accepted = true }
                  else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.clipActivateCurrent(); event.accepted = true }
                  else if (event.key === Qt.Key_Escape) {
                    if (text !== "") text = ""
                    else root.closeSettingsMenu()
                    event.accepted = true
                  }
                }
              }
            }
            ListFlickable {
              id: clipList
              width: parent.width
              height: Math.min(clipColumn.implicitHeight, root.maxCardH - 54 - 52 - 8)
              contentHeight: clipColumn.implicitHeight
              Column {
                id: clipColumn
                width: clipList.width
                spacing: 2
                Repeater {
                  model: root.settingsMenuOpen && root.settingsFocus === "clipboard" ? root.clipFilteredEntries : []
                  delegate: Item {
                    required property var modelData
                    required property int index
                    width: parent.width; height: 44
                    Rectangle {
                      anchors.fill: parent
                      radius: 6
                      color: (clipRowMouse.containsMouse || root.clipNavIndex === index) ? root.chip : "transparent"
                    }
                    Rectangle {
                      x: 4; width: 30; height: 30; radius: 8
                      anchors.verticalCenter: parent.verticalCenter
                      color: root.chip
                      Image {
                        id: clipThumb
                        anchors.centerIn: parent
                        width: 22; height: 22
                        source: modelData.type === "image" ? "file://" + modelData.path : ""
                        sourceSize: Qt.size(44, 44)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        visible: modelData.type === "image" && status === Image.Ready
                      }
                      G {
                        anchors.centerIn: parent
                        visible: !clipThumb.visible
                        text: modelData.type === "image" ? "IMG" : "󰅌"
                        color: root.dim
                        font.pixelSize: modelData.type === "image" ? 8 : 13
                        font.bold: modelData.type === "image"
                      }
                    }
                    Column {
                      x: 42; width: parent.width - 116
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: 1
                      T {
                        width: parent.width
                        text: ClipboardModel.kindLabel(modelData)
                        elide: Text.ElideRight
                        font.pixelSize: 9; font.bold: true
                      }
                      T {
                        width: parent.width
                        text: ClipboardModel.previewText(modelData)
                        elide: Text.ElideRight
                        color: root.fg
                        font.pixelSize: 11; font.bold: true
                      }
                    }
                    MouseArea {
                      id: clipRowMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: {
                        root.clipNavIndex = index
                        if (modelData.type === "image") {
                          var ep = mapToItem(settingsMenuRoot, clipRowMouse.mouseX, clipRowMouse.mouseY)
                          root.clipPreviewSrc = "file://" + modelData.path
                          root.clipPreviewX = ep.x
                          root.clipPreviewY = ep.y
                        }
                      }
                      onPositionChanged: function(mouse) {
                        if (modelData.type === "image") {
                          var pp = mapToItem(settingsMenuRoot, mouse.x, mouse.y)
                          root.clipPreviewSrc = "file://" + modelData.path
                          root.clipPreviewX = pp.x
                          root.clipPreviewY = pp.y
                        }
                      }
                      onExited: root.clipPreviewSrc = ""
                      onClicked: root.copyClipboardEntry(modelData)
                    }
                    Item {
                      width: 24; height: parent.height
                      anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
                      G {
                        anchors.centerIn: parent
                        text: "󰓅"
                        color: root.isClipPinned(modelData) ? root.fg : root.dim
                        font.pixelSize: 13
                      }
                      MouseArea {
                        id: clipPinMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.showTip(root.isClipPinned(modelData) ? strings.t("clipboard.unpin") : strings.t("clipboard.pin"), parent)
                        onExited: root.hideTip(parent)
                        onClicked: root.toggleClipPin(modelData)
                      }
                    }
                    Item {
                      width: 24; height: parent.height
                      anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                      G {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: clipDelMouse.containsMouse ? root.urgent : root.dim
                        font.pixelSize: 13
                      }
                      MouseArea {
                        id: clipDelMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.showTip(strings.t("clipboard.delete"), parent)
                        onExited: root.hideTip(parent)
                        onClicked: root.hideClipboardEntry(modelData)
                      }
                    }
                  }
                }
              }
            }

            T {
              width: parent.width
              visible: root.clipboardEntries.length === 0
              text: strings.t("clipboard.empty")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
            T {
              width: parent.width
              visible: root.clipboardEntries.length > 0 && root.clipFilteredEntries.length === 0
              text: strings.t("clipboard.noResults")
              wrapMode: Text.WordWrap
              font.pixelSize: 10
            }
          }

          // Enlarged preview of the image under the cursor.
          Item {
            visible: root.clipPreviewSrc !== "" && root.settingsFocus === "clipboard"
            z: 30
            x: Math.max(6, Math.min(root.clipPreviewX + 16, width > 0 ? settingsMenuRoot.width - 150 - 6 : 0))
            y: Math.max(6, Math.min(root.clipPreviewY + 16, settingsMenuRoot.height - 110 - 6))
            width: 150; height: 110
            Rectangle {
              anchors.fill: parent; radius: 10; color: root.chip
              Image {
                anchors.fill: parent; anchors.margins: 4
                source: root.clipPreviewSrc
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                visible: status === Image.Ready
              }
            }
          }

          // ---- Focus timer: custom duration, countdown, start/pause/reset.
          Column {
            opacity: root.settingsFocus === "timer" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 12

            T {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: root.timerFormat(root.timerRemaining)
              color: root.timerRunning
                ? (root.timerPhase === "break" ? root.green : root.fg) : root.dim
              font.pixelSize: 36; font.bold: true
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 8
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("timer.focusFor")
                color: root.dim; font.pixelSize: 11
              }
              Rectangle {
                width: 68; height: 30; radius: 8
                color: root.chip
                border.width: 1
                border.color: focusMinutesInput.activeFocus
                  ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                opacity: root.timerRunning ? 0.45 : 1
                TextInput {
                  id: focusMinutesInput
                  anchors.fill: parent
                  anchors.leftMargin: 6; anchors.rightMargin: 6
                  verticalAlignment: TextInput.AlignVCenter
                  horizontalAlignment: TextInput.AlignHCenter
                  color: root.fg; font.family: Style.font.family; font.pixelSize: 13
                  selectByMouse: true
                  enabled: !root.timerRunning
                  inputMethodHints: Qt.ImhDigitsOnly
                  validator: IntValidator { bottom: 1; top: SystemModel.maxDurationMinutes }
                  text: root.timerMinutesText
                  onTextChanged: root.timerMinutesText = text
                  onEditingFinished: if (acceptableInput) root.timerCommitMinutes(text)
                  onAccepted: root.timerCommitMinutes(text)
                  Keys.onEscapePressed: {
                    text = String(Math.round(root.timerFocusDuration / 60))
                    focus = false
                  }
                }
              }
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("timer.minutes")
                color: root.dim; font.pixelSize: 11
              }
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 8
              Rectangle {
                width: silenceLabel.implicitWidth + 28; height: 28; radius: 14
                color: root.timerSilence ? root.chip : "transparent"
                border.width: 1
                border.color: root.timerSilence ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  id: silenceLabel
                  anchors.centerIn: parent
                  text: (root.timerSilence ? "✓ " : "") + strings.t("timer.silence")
                  color: root.fg; font.pixelSize: 11
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var turningOff = root.timerSilence
                    root.timerSilence = !root.timerSilence
                    if (turningOff) root.endTimerSilence()
                    root.saveIslandState()
                  }
                }
              }
              Rectangle {
                width: pomodoroLabel.implicitWidth + 28; height: 28; radius: 14
                color: root.timerPomodoro ? root.chip : "transparent"
                border.width: 1
                border.color: root.timerPomodoro ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  id: pomodoroLabel
                  anchors.centerIn: parent
                  text: (root.timerPomodoro ? "✓ " : "") + strings.t("timer.pomodoro")
                  color: root.fg; font.pixelSize: 11
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { root.timerPomodoro = !root.timerPomodoro; root.saveIslandState() }
                }
              }
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 10
              Rectangle {
                width: 104; height: 34; radius: 17
                color: root.fg
                T {
                  anchors.centerIn: parent
                  text: root.timerRunning ? strings.t("timer.pause") : strings.t("timer.start")
                  color: "#000000"; font.pixelSize: 13; font.bold: true
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (root.timerRunning || root.timerCommitMinutes(focusMinutesInput.text))
                      root.timerToggle()
                  }
                }
              }
              Rectangle {
                width: 84; height: 34; radius: 17
                color: "transparent"
                border.width: 1; border.color: Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  anchors.centerIn: parent
                  text: strings.t("timer.reset")
                  color: root.fg; font.pixelSize: 13
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.timerReset()
                }
              }
            }
            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width * 0.72; height: 1
              color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.12)
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 8
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("timer.shutdown")
                font.pixelSize: 11
              }
              Rectangle {
                width: 58; height: 28; radius: 8
                color: root.chip
                border.width: 1
                border.color: shutdownMinutesInput.activeFocus
                  ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                opacity: shutdownProc.running ? 0.45 : 1
                TextInput {
                  id: shutdownMinutesInput
                  anchors.fill: parent
                  anchors.leftMargin: 5; anchors.rightMargin: 5
                  verticalAlignment: TextInput.AlignVCenter
                  horizontalAlignment: TextInput.AlignHCenter
                  color: root.fg; font.family: Style.font.family; font.pixelSize: 12
                  selectByMouse: true
                  enabled: !shutdownProc.running
                  inputMethodHints: Qt.ImhDigitsOnly
                  validator: IntValidator { bottom: 1; top: SystemModel.maxDurationMinutes }
                  text: root.shutdownMinutesText
                  onTextChanged: root.shutdownMinutesText = text
                  onAccepted: root.applyShutdownMinutes(text)
                  Keys.onEscapePressed: {
                    text = String(root.shutdownPreset || 30)
                    focus = false
                  }
                }
              }
              T {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("timer.minutes")
                color: root.dim; font.pixelSize: 10
              }
              Rectangle {
                width: shutdownActionLabel.implicitWidth + 22; height: 28; radius: 14
                color: root.shutdownEndAt > 0
                  && SystemModel.durationMinutes(root.shutdownMinutesText) === root.shutdownPreset
                  ? root.chip : "transparent"
                border.width: 1
                border.color: root.shutdownEndAt > 0
                  ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                opacity: shutdownProc.running ? 0.45 : 1
                T {
                  id: shutdownActionLabel
                  anchors.centerIn: parent
                  text: root.shutdownEndAt <= 0 ? strings.t("timer.schedule")
                    : SystemModel.durationMinutes(root.shutdownMinutesText) === root.shutdownPreset
                      ? strings.t("timer.cancelShutdown").arg(root.timerFormat(root.shutdownRemaining))
                      : strings.t("timer.reschedule")
                  color: root.fg; font.pixelSize: 10
                }
                MouseArea {
                  anchors.fill: parent
                  enabled: !shutdownProc.running
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: root.applyShutdownMinutes(shutdownMinutesInput.text)
                }
              }
            }
          }

          // ---- Seasonal overlay: choose a preset or build a custom item list.
          Column {
            id: overlayColumn
            opacity: root.settingsFocus === "overlay" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 5

            Row {
              width: parent.width
              height: 26
              spacing: 4
              Repeater {
                model: root.overlayPresetOptions
                delegate: Rectangle {
                  required property var modelData
                  readonly property bool chosen: root.overlayConfig.preset === modelData.id
                  width: presetLabel.implicitWidth + 14
                  height: 24
                  radius: 12
                  color: chosen ? root.chip : "transparent"
                  border.width: 1
                  border.color: chosen ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                  T {
                    id: presetLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.fg; font.pixelSize: 10; font.bold: chosen
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectOverlayPreset(modelData.id)
                  }
                }
              }
            }
            Row {
              width: parent.width
              height: 24
              spacing: 6
              Rectangle {
                width: autoLabel.implicitWidth + 20; height: 24; radius: 12
                color: root.overlayAuto ? root.chip : "transparent"
                border.width: 1
                border.color: root.overlayAuto ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  id: autoLabel
                  anchors.centerIn: parent
                  text: strings.t("overlay.auto")
                  color: root.fg; font.pixelSize: 10; font.bold: root.overlayAuto
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setOverlayAuto(!root.overlayAuto)
                }
              }
              Rectangle {
                width: customLabel.implicitWidth + 20; height: 24; radius: 12
                color: root.overlayConfig.preset === "custom" && !root.overlayAuto ? root.chip : "transparent"
                border.width: 1
                border.color: root.overlayConfig.preset === "custom" && !root.overlayAuto
                  ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  id: customLabel
                  anchors.centerIn: parent
                  text: strings.t("overlay.custom")
                  color: root.fg; font.pixelSize: 10
                  font.bold: root.overlayConfig.preset === "custom" && !root.overlayAuto
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.selectOverlayCustom()
                }
              }
              Rectangle {
                width: resetLabel.implicitWidth + 20; height: 24; radius: 12
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                T {
                  id: resetLabel
                  anchors.centerIn: parent
                  text: strings.t("overlay.reset")
                  color: root.dim; font.pixelSize: 10
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.resetOverlay()
                }
              }
              Item {
                width: parent.width - autoLabel.parent.width - customLabel.parent.width
                  - resetLabel.parent.width - 18
                height: 24
                T {
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  text: root.overlayAuto ? strings.t("overlay.autoBadge") : strings.t("overlay.manual")
                  font.pixelSize: 9
                }
              }
            }
            T {
              width: parent.width
              visible: !root.overlayEnabled
              text: strings.t("overlay.offHint")
              color: root.dim
              font.pixelSize: 10
              wrapMode: Text.WordWrap
            }
            T {
              width: parent.width
              text: strings.t("overlay.items")
              color: root.dim
              font.pixelSize: 10
            }
            Flickable {
              id: overlayItemsFlick
              width: parent.width
              height: 30
              clip: true
              contentWidth: overlayItemRow.implicitWidth
              contentHeight: height
              interactive: contentWidth > width
              T {
                visible: root.overlayConfig.items.length === 0
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("overlay.empty")
                color: root.dim
                font.pixelSize: 10
              }
              Row {
                id: overlayItemRow
                height: parent.height
                spacing: 5
                Repeater {
                  model: root.overlayConfig.items
                  delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool imageItem: OverlayModel.isImageItem(modelData)
                    readonly property string label: OverlayModel.itemLabel(modelData)
                    width: Math.min(150, itemLabel.implicitWidth + (imageItem ? 58 : 30))
                    height: 26
                    radius: 13
                    color: root.chip
                    border.width: 1
                    border.color: Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.3)
                    Image {
                      visible: parent.imageItem && status === Image.Ready
                      x: 5; width: 20; height: 20
                      anchors.verticalCenter: parent.verticalCenter
                      source: parent.imageItem ? root.resolveOverlaySource(modelData) : ""
                      fillMode: Image.PreserveAspectFit
                      asynchronous: true
                    }
                    T {
                      id: itemLabel
                      anchors {
                        left: parent.left; leftMargin: parent.imageItem ? 28 : 8
                        right: removeItem.left; rightMargin: 2
                        verticalCenter: parent.verticalCenter
                      }
                      text: parent.label
                      elide: Text.ElideRight
                      color: root.fg; font.pixelSize: 11
                    }
                    T {
                      id: removeItem
                      anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                      text: "×"
                      color: root.dim; font.pixelSize: 13
                    }
                    MouseArea {
                      anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                      width: 24
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.removeOverlayItem(index)
                    }
                  }
                }
              }
            }
            Row {
              width: parent.width
              height: 28
              spacing: 6
              Rectangle {
                width: parent.width - 68; height: 28; radius: 8
                color: "transparent"
                border.width: 1
                border.color: root.overlayItemInputInvalid
                  ? root.urgent : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.45)
                TextInput {
                  id: overlayItemInput
                  anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                  verticalAlignment: TextInput.AlignVCenter
                  color: root.fg
                  font.family: Style.font.family
                  font.pixelSize: 10
                  selectByMouse: true
                  clip: true
                  onTextChanged: root.overlayItemInputInvalid = false
                  onAccepted: if (root.addOverlayItem(text, true)) text = ""
                }
                T {
                  anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                  text: strings.t("overlay.itemPlaceholder")
                  font.pixelSize: 10
                  visible: overlayItemInput.text === "" && !overlayItemInput.activeFocus
                }
              }
              RoundChip {
                box: 28
                glyph: "󰉋"
                tip: strings.t("overlay.pickFile")
                onHit: root.pickOverlayImage()
              }
              RoundChip {
                box: 28
                glyph: "＋"
                tip: strings.t("overlay.add")
                onHit: if (root.addOverlayItem(overlayItemInput.text, true)) overlayItemInput.text = ""
              }
            }
            SliderRow {
              glyph: "󰏰"
              label: strings.t("overlay.count")
              value: root.overlayCount
              minimum: 0; maximum: 200; stepSize: 1; integer: true
              readout: Commons.I18n.formatNumber(root.overlayCount)
              enabled: root.overlayConfig.items.length > 0
              dimmed: root.overlayConfig.items.length === 0
              onMoved: function(value) { root.previewOverlaySetting("count", value) }
            }
            SliderRow {
              glyph: "󰔚"
              label: strings.t("overlay.speed")
              value: root.overlaySpeed
              minimum: 0.2; maximum: 3; stepSize: 0.1
              readout: Commons.I18n.formatNumber(root.overlaySpeed, 1) + "×"
              enabled: root.overlayConfig.items.length > 0
              dimmed: root.overlayConfig.items.length === 0
              onMoved: function(value) { root.previewOverlaySetting("speed", value) }
            }
            SliderRow {
              glyph: "󰏰"
              label: strings.t("overlay.size")
              value: root.overlaySize
              minimum: 6; maximum: 96; stepSize: 1; integer: true
              readout: Commons.I18n.formatNumber(root.overlaySize) + "px"
              enabled: root.overlayConfig.items.length > 0
              dimmed: root.overlayConfig.items.length === 0
              onMoved: function(value) { root.previewOverlaySetting("size", value) }
            }
            SliderRow {
              glyph: "󰃠"
              label: strings.t("overlay.opacity")
              value: root.overlayOpacity
              minimum: 0.1; maximum: 1; stepSize: 0.05
              readout: Commons.I18n.formatNumber(Math.round(root.overlayOpacity * 100)) + "%"
              enabled: root.overlayConfig.items.length > 0
              dimmed: root.overlayConfig.items.length === 0
              onMoved: function(value) { root.previewOverlaySetting("opacity", value) }
            }
          }

          // ---- Displays: pick the screen the pill lives on, jump focus to a
          //      monitor, and see which display is which at a glance.
          Column {
            opacity: root.settingsFocus === "displays" ? 1 : 0
            visible: opacity > 0.01
            x: 18; y: 54; width: parent.width - 36
            spacing: 10

            T {
              width: parent.width
              text: strings.t("displays.pill")
              color: root.dim
              font.pixelSize: 11
            }
            Row {
              spacing: 6
              Repeater {
                model: root.screenChoiceChips
                delegate: Rectangle {
                  required property var modelData
                  readonly property bool chosen: root.screenChoice === modelData.value
                  width: chipText.implicitWidth + 20; height: 26; radius: 13
                  color: chosen ? root.chip : "transparent"
                  border.width: 1
                  border.color: chosen ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
                  T {
                    id: chipText
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.fg; font.pixelSize: 11; font.bold: chosen
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.saveScreenChoice(modelData.value)
                  }
                }
              }
            }
            Rectangle {
              width: parent.width; height: 1
              color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.12)
            }
            Column {
              width: parent.width
              spacing: 4
              Repeater {
                model: root.monitorRows
                delegate: Rectangle {
                  required property var modelData
                  readonly property bool hasFocus: modelData.name === root.focusedMonitorName
                  readonly property bool hostsPill: modelData.name === root.islandScreenName
                  readonly property bool chosen:
                    root.settingsFocus === "displays" && root.displaysNavIndex === index
                  width: parent.width; height: 30; radius: 8
                  color: chosen ? root.chip : "transparent"
                  border.width: 1
                  border.color: Qt.rgba(root.dim.r, root.dim.g, root.dim.b, chosen ? 0.9 : 0.3)
                  Row {
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    T {
                      text: modelData.name
                      color: root.fg; font.pixelSize: 12; font.bold: hasFocus
                      width: Math.min(implicitWidth, 96)
                      elide: Text.ElideRight
                    }
                    T {
                      text: modelData.w + "×" + modelData.h
                      color: root.dim; font.pixelSize: 11
                    }
                    T {
                      text: Math.round(modelData.scale * 100) + "%"
                      color: root.dim; font.pixelSize: 11
                    }
                    T {
                      text: "@" + modelData.x + "," + modelData.y
                      color: root.dim; font.pixelSize: 11
                    }
                  }
                  Row {
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Rectangle {
                      visible: hostsPill
                      width: hereText.implicitWidth + 14; height: 16; radius: 8
                      color: root.chip
                      border.width: 1
                      border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.3)
                      T {
                        id: hereText
                        anchors.centerIn: parent
                        text: strings.t("displays.here")
                        color: root.fg; font.pixelSize: 9; font.bold: true
                      }
                    }
                    T {
                      visible: hasFocus
                      text: "●"
                      color: root.fg; font.pixelSize: 10
                      anchors.verticalCenter: parent.verticalCenter
                    }
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.displaysNavIndex = index
                      root.focusDisplay(modelData.name)
                    }
                  }
                }
              }
            }
          }

          // ---- Row action menu: floats over the list so the card stays put.
          Item {
            id: settingsContextLayer
            visible: root.settingsContextOpen
            z: 30
            x: 0; y: 46; width: parent.width; height: parent.height - 46
            MouseArea { anchors.fill: parent; onClicked: root.closeSettingsContext() }
            Rectangle {
              id: settingsContextCard
              readonly property real menuW: 196
              readonly property real menuH: settingsContextColumn.implicitHeight + 8
              x: Math.max(8, Math.min(root.settingsContextX + 24, parent.width - menuW - 8))
              y: Math.max(4, Math.min(root.settingsContextY - 46 + 27, parent.height - menuH - 8))
              width: menuW
              height: menuH
              radius: 10
              color: Qt.rgba(0, 0, 0, 0.94)
              border.width: 1
              border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.18)
              Column {
                id: settingsContextColumn
                x: 4; y: 4; width: parent.width - 8
                spacing: 0
                Repeater {
                  model: root.settingsContextActions
                  delegate: Rectangle {
                    required property var modelData
                    width: parent.width; height: 28; radius: 6
                    color: settingsContextRowMouse.containsMouse ? root.chip : "transparent"
                    T {
                      anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                      text: modelData.label
                      elide: Text.ElideRight
                      color: modelData.danger ? root.urgent : root.fg
                      font.pixelSize: 11
                    }
                    MouseArea {
                      id: settingsContextRowMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.settingsContextAction(modelData.id)
                    }
                  }
                }
              }
            }
          }
          // Vertical wheel over a scrollable list is consumed by the list
          // itself; over the rest of the menu it reaches the pill's wheel
          // handler and moves to the neighbouring menu. A sideways wheel or
          // touchpad swipe still moves between menus anywhere. This
          // transparent layer only handles the horizontal wheel: clicks,
          // drags and hovers pass through to the rows and lists below.
          Item {
            anchors.fill: parent
            z: 40
            visible: settingsMenuRoot.opacity > 0
            WheelHandler {
              acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
              orientation: Qt.Horizontal
              onWheel: function(event) {
                event.accepted = true
                pill.wheelHorizontal(event.angleDelta.x, event.angleDelta.y)
              }
            }
          }
        }
        // ================= Tray app menu =================
        // One app's own D-Bus menu, drawn inside the island.
        Item {
          x: 0; y: 0; width: parent.width; height: parent.height
          opacity: root.trayMenuOpen ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(130) } }

          Item {
            x: 18; y: 12; width: parent.width - 36; height: 32
            Row {
              id: trayHeaderRow
              anchors { left: parent.left; right: trayClose.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
              spacing: 8
              IconBtn {
                id: trayBack
                visible: root.trayMenuDepth > 0
                box: 24
                glyph: "󰅁"
                anchors.verticalCenter: parent.verticalCenter
                onHit: root.leaveTraySubmenu()
              }
              T {
                width: trayHeaderRow.width - (root.trayMenuDepth > 0 ? 32 : 0)
                text: root.trayMenuTitle
                elide: Text.ElideRight
                color: root.fg; font.pixelSize: 13; font.bold: true
              }
            }
            IconBtn {
              id: trayClose
              box: 24
              glyph: "󰅖"
              ink: root.dim
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              onHit: root.closeTrayMenu()
            }
          }

          ListFlickable {
            id: trayMenuList
            x: 14; y: 50; width: parent.width - 28
            height: Math.max(0, parent.height - 62)
            contentHeight: root.trayWindowMoveOpen ? trayMoveRow.implicitHeight : trayMenuColumn.implicitHeight
            // Move-to-workspace: the numbered workspaces laid out sideways
            // as chips instead of a tall list. The current one is filled.
            Row {
              id: trayMoveRow
              visible: root.trayWindowMoveOpen
              anchors.horizontalCenter: parent.horizontalCenter
              y: 8
              spacing: 6
              Repeater {
                model: root.trayWindowMoveOpen ? root.trayMenuRows : []
                delegate: Rectangle {
                  required property var modelData
                  required property int index
                  readonly property bool current: root.trayMoveWindow !== null
                    && modelData.workspaceId === Number(root.trayMoveWindow.workspaceId)
                  readonly property bool selected: root.trayNavIndex === index
                  width: 36; height: 36; radius: 10
                  color: current ? root.fg
                    : ((selected || trayMoveChipMouse.containsMouse) ? root.chip : "transparent")
                  border.width: current ? 0 : 1
                  border.color: selected && !current ? root.fg
                    : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.35)
                  T {
                    anchors.centerIn: parent
                    text: modelData.text
                    color: current ? "#000000" : root.fg
                    font.pixelSize: 14; font.bold: current
                  }
                  MouseArea {
                    id: trayMoveChipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: { root.trayNavIndex = index; root.showTip("Move to workspace " + String(modelData.workspaceId), parent) }
                    onExited: root.hideTip(parent)
                    onClicked: {
                      root.performWindowAction("moveToWorkspace", root.trayMoveWindow, modelData.workspaceId)
                      root.closeTrayMenu()
                    }
                  }
                }
              }
            }
            Column {
              id: trayMenuColumn
              visible: !root.trayWindowMoveOpen
              width: trayMenuList.width
              spacing: 0
              Repeater {
                model: root.trayMenuRows
                delegate: Item {
                  required property var modelData
                  required property int index
                  width: trayMenuColumn.width
                  height: modelData.isSeparator ? 9 : 28
                  opacity: modelData.enabled ? 1 : 0.45
                  Rectangle {
                    visible: modelData.isSeparator
                    anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    height: 1
                    color: root.dim; opacity: 0.25
                  }
                  Rectangle {
                    visible: !modelData.isSeparator
                    anchors.fill: parent
                    radius: 6
                    color: (trayEntryMouse.containsMouse || root.trayNavIndex === index) && modelData.enabled ? root.chip : "transparent"
                  }
                  G {
                    visible: !modelData.isSeparator && modelData.buttonType !== QsMenuButtonType.None
                    width: 18
                    anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.checkState === Qt.Checked ? "󰄬" : ""
                    font.pixelSize: 11
                  }
                  G {
                    id: trayRowGlyph
                    visible: !modelData.isSeparator && String(modelData.glyph || "") !== ""
                    width: 18
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    horizontalAlignment: Text.AlignHCenter
                    text: String(modelData.glyph || "")
                    color: root.dim; font.pixelSize: 11
                  }
                  Image {
                    id: trayEntryIcon
                    visible: !modelData.isSeparator && String(modelData.icon || "") !== ""
                    anchors { left: parent.left; leftMargin: 24; verticalCenter: parent.verticalCenter }
                    width: 15; height: 15
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 30
                    sourceSize.height: 30
                    source: String(modelData.icon || "")
                  }
                  T {
                    visible: !modelData.isSeparator
                    anchors {
                      left: parent.left
                      leftMargin: trayEntryIcon.visible ? 46
                        : (modelData.buttonType !== QsMenuButtonType.None ? 26
                        : (trayRowGlyph.visible ? 30 : 12))
                      right: trayRowActions.visible ? trayRowActions.left
                        : (trayRowClose.visible ? trayRowClose.left : traySubmenuGlyph.left)
                      rightMargin: 8
                      verticalCenter: parent.verticalCenter
                    }
                    text: modelData.text
                    elide: Text.ElideRight
                    color: root.fg; font.pixelSize: 11
                  }
                  G {
                    id: traySubmenuGlyph
                    visible: !modelData.isSeparator && modelData.hasChildren
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "󰅂"
                    color: root.dim; font.pixelSize: 11
                  }
                  MouseArea {
                    id: trayEntryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !modelData.isSeparator && modelData.enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onEntered: root.trayNavIndex = index
                    onClicked: root.triggerTrayEntry(modelData)
                  }
                  // Window rows carry a close button so a list of same-app
                  // windows can end one without leaving the card.
                  Item {
                    id: trayRowClose
                    visible: !modelData.isSeparator && !!modelData.isWindowRow
                    width: 24; height: parent.height
                    anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
                    G {
                      anchors.centerIn: parent
                      text: "󰅖"
                      color: trayRowCloseMouse.containsMouse ? root.urgent : root.dim
                      font.pixelSize: 12
                    }
                    MouseArea {
                      id: trayRowCloseMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: root.showTip("Close window", parent)
                      onExited: root.hideTip(parent)
                      onClicked: root.closeWindow(modelData.window)
                    }
                  }
                  // Window rows carry an actions button opening what can be
                  // done with that window, one level down in the same card.
                  Item {
                    id: trayRowActions
                    visible: !modelData.isSeparator && !!modelData.isWindowRow
                    width: 24; height: parent.height
                    anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
                    G {
                      anchors.centerIn: parent
                      text: "󰅂"
                      color: trayRowActionsMouse.containsMouse ? root.fg : root.dim
                      font.pixelSize: 12
                    }
                    MouseArea {
                      id: trayRowActionsMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: root.showTip("Window actions", parent)
                      onExited: root.hideTip(parent)
                      onClicked: root.openWindowActions(modelData)
                    }
                  }
                }
              }
            }
          }
        }

        // ================= Page 3: lyrics =================
        Item {
          x: 0; y: 0; width: parent.width; height: parent.height
          opacity: view.card3 ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }

          T {
            x: 18; y: 12
            width: parent.width - 36 - overlayChip.width - (root.hasSyncedLines ? offsetGroup.width + 18 : 10)
            text: root.hasMedia ? (root.player.trackArtist !== "" ? root.player.trackArtist + " — " + root.player.trackTitle : root.player.trackTitle) : ""
            elide: Text.ElideRight
            font.pixelSize: 11
          }
          Row {
            id: offsetGroup
            visible: root.hasSyncedLines
            anchors { right: overlayChip.left; rightMargin: 8; verticalCenter: overlayChip.verticalCenter }
            spacing: 4
            Rectangle {
              width: 24; height: 24; radius: 12
              color: root.chip
              T { anchors.centerIn: parent; text: "−"; color: root.fg; font.pixelSize: 13 }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: root.showTip(strings.t("lyrics.offset"), parent)
                onExited: root.hideTip(parent)
                onClicked: root.adjustLyricsOffset(-0.1)
              }
            }
            Rectangle {
              width: 54; height: 24; radius: 12
              color: "transparent"
              border.width: 1
              border.color: Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
              T {
                anchors.centerIn: parent
                text: root.lyricsOffsetLabel()
                color: root.lyricsOffset !== 0 ? root.fg : root.dim
                font.pixelSize: 10; font.bold: root.lyricsOffset !== 0
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: root.showTip(strings.t("lyrics.offsetReset"), parent)
                onExited: root.hideTip(parent)
                onClicked: root.clearLyricsOffset()
              }
            }
            Rectangle {
              width: 24; height: 24; radius: 12
              color: root.chip
              T { anchors.centerIn: parent; text: "+"; color: root.fg; font.pixelSize: 13 }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: root.showTip(strings.t("lyrics.offset"), parent)
                onExited: root.hideTip(parent)
                onClicked: root.adjustLyricsOffset(0.1)
              }
            }
          }
          Rectangle {
            id: overlayChip
            anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 8 }
            width: overlayChipLabel.implicitWidth + 24; height: 24; radius: 12
            color: root.lyricsOverlayOn ? root.chip : "transparent"
            border.width: 1
            border.color: root.lyricsOverlayOn ? root.fg : Qt.rgba(root.dim.r, root.dim.g, root.dim.b, 0.55)
            T {
              id: overlayChipLabel
              anchors.centerIn: parent
              text: (root.lyricsOverlayOn ? "✓ " : "") + strings.t("lyrics.overlay")
              color: root.fg; font.pixelSize: 11
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setLyricsOverlay(!root.lyricsOverlayOn)
            }
          }

          // The whole stack of synced lines; the column slides so the line
          // being sung sits in the middle. Click a line to seek to it.
          Item {
            id: lyricCard
            x: 18; y: 30; width: parent.width - 36; height: parent.height - 56
            clip: true
            visible: root.hasSyncedLines
            readonly property real lineH: 34
            Column {
              width: parent.width
              spacing: 4
              y: lyricCard.height / 2 - lyricCard.lineH / 2 - root.lyricIndex * (lyricCard.lineH + spacing)
              Behavior on y { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
              Repeater {
                model: root.hasSyncedLines && root.page === root.lyricsPage ? root.lyrics.lines : []
                delegate: T {
                  required property int index
                  required property var modelData
                  readonly property int dist: Math.abs(index - root.lyricIndex)
                  width: parent ? parent.width : 0
                  height: lyricCard.lineH
                  verticalAlignment: Text.AlignVCenter
                  wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                  maximumLineCount: 2
                  text: modelData.text
                  elide: Text.ElideRight
                  color: dist === 0 ? root.fg : root.dim
                  opacity: dist === 0 ? 1 : Math.max(0.3, 0.85 - dist * 0.2)
                  font.pixelSize: dist === 0 ? 14 : 12; font.bold: dist === 0
                  MouseArea {
                    anchors.fill: parent
                    onClicked: {
                      var p = root.player
                      if (p && p.canSeek && p.positionSupported) root.seekPlayer(p, modelData.time)
                    }
                  }
                }
              }
            }
          }

          // Plain lyrics when the track has no timestamps, then placeholders
          // for instrumental tracks, misses and idle.
          T {
            x: 18; y: 30; width: parent.width - 36; height: parent.height - 56
            visible: !root.hasSyncedLines && root.hasPlainLines
            text: root.lyrics ? root.lyrics.plain : ""
            wrapMode: Text.Wrap
            color: root.fg
          }
          T {
            anchors.centerIn: parent
            visible: !root.hasSyncedLines && !root.hasPlainLines
            text: !root.hasMedia ? "Nothing playing"
              : (root.lyrics && root.lyrics.instrumental ? "Instrumental"
              : (root.lyrics ? "No lyrics found" : "Looking up lyrics…"))
            font.pixelSize: 13
          }
        }

        // Page dots, shared by both cards; click to switch.
        Row {
          anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
          spacing: 6
          opacity: root.takeover === "" && root.expanded && !root.settingsMenuOpen && !root.trayMenuOpen && !root.launcherOpen ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: Style.duration(160) } }
          Repeater {
            model: root.pageCount
            delegate: Rectangle {
              required property int index
              width: root.page === index ? 14 : 5; height: 5; radius: 2.5
              color: root.page === index ? root.fg : root.dim
              Behavior on width { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }
              MouseArea {
                anchors.fill: parent; anchors.margins: -6
                hoverEnabled: true
                onEntered: root.showTip(["Now playing", "Controls", "System info", "Lyrics"][index] || "", parent)
                onExited: root.hideTip(parent)
                onClicked: root.page = index
              }
            }
          }
        }

        // Shortcuts are part of the island surface, not the bar.
        Row {
          id: settingsShortcutButtons
          x: parent.width - width - 16
          y: 14
          width: root.batteryPresent ? 110 : 52; height: 24
          spacing: 4
          z: 10
          visible: root.takeover === "" && root.expanded && !root.settingsMenuOpen && !root.trayMenuOpen && !root.launcherOpen && root.page === 0
          Rectangle {
            width: 54; height: 24; radius: 12; color: root.chip
            visible: root.batteryPresent
            Row {
              anchors.centerIn: parent
              spacing: 3
              G {
                text: root.batteryGlyph
                color: root.batteryFraction <= 0.15 ? root.urgent : root.fg
                font.pixelSize: 14
                anchors.verticalCenter: parent.verticalCenter
              }
              T {
                visible: root.batteryPresent
                text: Commons.I18n.formatNumber(Math.round(root.batteryFraction * 100)) + "%"
                color: root.fg; font.pixelSize: 10
                anchors.verticalCenter: parent.verticalCenter
              }
            }
            MouseArea {
              anchors.fill: parent; hoverEnabled: true
              onEntered: root.showTip(strings.t("battery.title") + " settings", parent)
              onExited: root.hideTip(parent)
              onClicked: root.toggleSettingsMenu("battery")
            }
          }
          RoundChip {
            box: 24
            glyph: root.ethernetConnected ? "󰈀"
              : (root.connectedWifi ? "󰤨" : (Networking.wifiEnabled ? "󰤭" : "󰤮"))
            ink: root.ethernetConnected || root.connectedWifi ? root.fg : root.dim
            tip: root.ethernetConnected
              ? strings.t("wifi.ethernet") + " · " + String(root.connectedWired.name || "")
              : "Wi-Fi settings"
            onHit: root.toggleSettingsMenu("wifi")
          }
          RoundChip {
            box: 24
            glyph: root.btConnectedName !== "" ? "󰂱" : (root.btAdapter && root.btAdapter.enabled ? "󰂯" : "󰂲")
            ink: root.btAdapter && root.btAdapter.enabled ? root.fg : root.dim
            tip: "Bluetooth settings"
            onHit: root.toggleSettingsMenu("bluetooth")
          }
        }

        // ================= Launcher: the pill becomes a search field =================
        Item {
          id: launcherView
          anchors.fill: parent
          z: 25
          opacity: root.launcherOpen ? 1 : 0
          visible: opacity > 0.01
          Behavior on opacity { NumberAnimation { duration: Style.duration(130); easing.type: Easing.OutCubic } }

          Item {
            id: launcherHeader
            x: 0; y: 0; width: parent.width; height: 58

            IconBtn {
              id: launcherMenuBack
              anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
              visible: root.launcherMenuCanGoBack()
              box: 30
              glyph: "󰁍"
              ink: root.dim
              tip: strings.t("launcher.menuBack")
              onHit: {
                root.backLauncherMenu()
                if (launcherInput) launcherInput.forceActiveFocus()
              }
            }

            G {
              id: launcherSearchGlyph
              anchors {
                left: parent.left
                leftMargin: 18
                verticalCenter: parent.verticalCenter
              }
              visible: !launcherMenuBack.visible
              text: root.launcherMenuView ? "󰍜" : "󰍉"
              color: root.launcherSearching ? root.accent : root.fg
              font.pixelSize: 20
            }

            Row {
              id: launcherActions
              anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
              spacing: 4

              IconBtn {
                visible: root.launcherQuery !== ""
                box: 26
                glyph: "󰅖"
                ink: root.dim
                tip: strings.t("launcher.clear")
                onHit: {
                  root.setLauncherQuery("")
                  if (launcherInput) launcherInput.forceActiveFocus()
                }
              }
              Rectangle {
                width: 36; height: 20; radius: 10
                color: launcherEsc.containsMouse ? root.chip : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.06)
                T {
                  anchors.centerIn: parent
                  text: "esc"
                  font.pixelSize: 9
                  color: root.dim
                }
                MouseArea {
                  id: launcherEsc
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.closeLauncher()
                }
              }
            }

            TextInput {
              id: launcherInput
              anchors {
                left: launcherMenuBack.visible ? launcherMenuBack.right : launcherSearchGlyph.right
                leftMargin: launcherMenuBack.visible ? 8 : 13
                right: launcherActions.left; rightMargin: 8
                verticalCenter: parent.verticalCenter
              }
              height: 34
              verticalAlignment: TextInput.AlignVCenter
              color: root.fg
              selectionColor: root.accent
              selectedTextColor: "#000000"
              font.family: Style.font.family
              font.pixelSize: 17
              selectByMouse: true
              clip: true
              focus: root.launcherOpen
              onTextChanged: if (root.launcherQuery !== text) root.setLauncherQuery(text)
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                  if (root.launcherQuery !== "") root.setLauncherQuery("")
                  else root.closeLauncher()
                  event.accepted = true
                }
                else if (event.key === Qt.Key_Down) { root.moveLauncher(1); event.accepted = true }
                else if (event.key === Qt.Key_Up) { root.moveLauncher(-1); event.accepted = true }
                else if (event.key === Qt.Key_PageDown) { root.moveLauncher(6); event.accepted = true }
                else if (event.key === Qt.Key_PageUp) { root.moveLauncher(-6); event.accepted = true }
                else if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Left)
                         && root.launcherQuery === "") {
                  root.backLauncherMenu()
                  event.accepted = true
                }
                else if (event.key === Qt.Key_Tab) {
                  root.moveLauncher((event.modifiers & Qt.ShiftModifier) ? -1 : 1)
                  event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  root.activateLauncher()
                  event.accepted = true
                }
                if (event.key === Qt.Key_Alt) root.launcherMenuAltHeld = true
              }
              Keys.onReleased: function(event) {
                if (event.key === Qt.Key_Alt) root.launcherMenuAltHeld = false
              }
            }

            T {
              anchors.fill: launcherInput
              verticalAlignment: Text.AlignVCenter
              visible: !launcherInput.text && !launcherInput.preeditText
              text: root.launcherMenuView
                ? root.launcherMenuTitle() + "…"
                : strings.t("launcher.placeholder")
              color: root.dim
              font.pixelSize: 17
              elide: Text.ElideRight
            }
          }

          Rectangle {
            x: 16; y: 58; width: parent.width - 32; height: 1
            color: root.chip
          }

          ListView {
            id: launcherList
            x: 8; y: 62; width: parent.width - 16
            height: Math.max(0, parent.height - 62 - 30)
            model: root.launcherResults
            spacing: 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.launcherIndex

            delegate: Rectangle {
              id: launcherRow
              required property var modelData
              required property int index
              width: launcherList.width
              height: 42
              radius: 8
              opacity: launcherRow.modelData.disabled ? 0.46 : 1
              color: index === root.launcherIndex ? root.chip
                : (rowMouse.containsMouse ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.06) : "transparent")

              Rectangle {
                anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                width: 26; height: 26; radius: 7
                color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.08)

                Image {
                  id: rowAppIcon
                  anchors.centerIn: parent
                  width: 18; height: 18
                  sourceSize: Qt.size(36, 36)
                  fillMode: Image.PreserveAspectFit
                  asynchronous: true
                  visible: String(source || "").length > 0 && status !== Image.Error
                  source: {
                    var row = launcherRow.modelData
                    var iconName = row.appIcon || (row.kind === "app" || row.kind === "window" ? row.icon : "")
                    if (!iconName) return ""
                    // Window rows carry an already resolved image or file URL;
                    // iconPath() only takes bare names.
                    var resolved = String(iconName)
                    if (resolved.indexOf("image://") === 0 || resolved.indexOf("file://") === 0)
                      return resolved
                    var appLibrary = root.shell ? root.shell.appLibrary : null
                    if (appLibrary && typeof appLibrary.iconSource === "function")
                      return appLibrary.iconSource(iconName)
                    return Quickshell.iconPath(iconName, true)
                  }
                }
                Text {
                  anchors.centerIn: parent
                  visible: String(rowAppIcon.source || "").length === 0
                    || rowAppIcon.status === Image.Error
                  width: 36
                  height: parent.height
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  textFormat: Text.PlainText
                  text: launcherRow.modelData.kind === "app" ? "󰀻"
                    : (launcherRow.modelData.glyph || "󰈔")
                  color: root.fg
                  // The selected menu font may not contain Nerd Font glyphs
                  // (for example OpenMono); per-entry iconFont can override.
                  font.family: launcherRow.modelData.iconFont || "JetBrainsMono Nerd Font"
                  font.pixelSize: 18
                }
              }

              Column {
                anchors {
                  left: parent.left; leftMargin: 44
                  right: root.launcherMenuView ? launcherChevron.left : launcherKind.left
                  rightMargin: 8
                  verticalCenter: parent.verticalCenter
                }
                spacing: 1
                T {
                  width: parent.width
                  text: launcherRow.modelData.title || ""
                  elide: Text.ElideRight
                  color: root.fg; font.pixelSize: 13; font.bold: true
                }
                T {
                  width: parent.width
                  text: launcherRow.modelData.subtitle || ""
                  elide: Text.ElideRight
                  font.pixelSize: 10
                }
              }

              T {
                id: launcherKind
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                visible: !root.launcherMenuView
                text: launcherRow.modelData.kind === "app" ? strings.t("launcher.application")
                  : launcherRow.modelData.kind === "window" ? strings.t("launcher.window")
                  : launcherRow.modelData.kind === "command" ? strings.t("launcher.omarchy")
                  : (launcherRow.modelData.kind === "menu-entry" || launcherRow.modelData.kind === "menu-row"
                    || launcherRow.modelData.kind === "menu-app" || launcherRow.modelData.kind === "menu-root"
                    || launcherRow.modelData.kind === "menu-info")
                    ? strings.t("launcher.omarchyMenuType")
                  : launcherRow.modelData.kind === "menu-back" ? strings.t("launcher.menuBack")
                  : launcherRow.modelData.kind === "folder" ? strings.t("launcher.folder")
                  : launcherRow.modelData.kind === "file" ? strings.t("launcher.file")
                  : strings.t("launcher.web")
                font.pixelSize: 9
              }

              G {
                id: launcherChevron
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                visible: root.launcherMenuView && Number(launcherRow.modelData.childCount || 0) > 0
                text: "›"
                color: index === root.launcherIndex ? root.fg : root.dim
                font.pixelSize: 19
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                enabled: !launcherRow.modelData.disabled && launcherRow.modelData.kind !== "menu-info"
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.launcherIndex = launcherRow.index
                onClicked: root.activateLauncherResult(launcherRow.modelData)
              }
            }
          }

          T {
            anchors.centerIn: launcherList
            visible: root.launcherResults.length === 0
            text: strings.t("launcher.noResults")
            font.pixelSize: 12
          }

          Item {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 8 }
            height: 20
            T {
              anchors.verticalCenter: parent.verticalCenter
              text: root.launcherMenuView
                ? strings.t("launcher.menuHint")
                : strings.t("launcher.hint")
              font.pixelSize: 10
            }
            T {
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              text: root.launcherSearching ? strings.t("launcher.searching")
                : strings.t("launcher.results").arg(root.launcherResults.length)
              font.pixelSize: 10
            }
          }
        }
      }
    }

    // Tooltip bubble: visual only, outside the input mask.
    Rectangle {
      id: tip
      opacity: root.tipText !== "" && root.expanded && root.takeover === "" ? 1 : 0
      visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
      width: tipLabel.implicitWidth + 20
      height: tipLabel.implicitHeight + 10
      radius: height / 2
      color: root.bodyColor
      border.width: 1
      border.color: root.chip
      x: Math.max(4, Math.min(win.width - width - 4, root.tipCx - width / 2))
      y: pill.y + pill.height + 6
      T {
        id: tipLabel
        anchors.centerIn: parent
        text: root.tipText
        color: root.fg; font.pixelSize: 11
      }
    }
  }
}
