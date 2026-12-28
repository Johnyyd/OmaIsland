import QtQuick
import Quickshell.Io
import "../OverlayModel.js" as OverlayModel
import "../Settings.js" as Settings

// Seasonal overlay state and actions, kept out of Main.qml. The host supplies
// persistence (settings, configEntry, saveSettingsCache), the translation
// object and the overlay page handle; everything visual stays in
// SeasonalOverlayWindow and OverlaySettingsPage.
Item {
  id: controller
  required property Item host
  required property var strings

  readonly property var overlayConfig: OverlayModel.readConfig(host.settings)
  readonly property bool overlayEnabled: overlayConfig.enabled
  readonly property bool overlayAuto: overlayConfig.auto
  readonly property bool overlayCatch: overlayConfig.catchEnabled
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

  function hasPreset(name) {
    return Object.prototype.hasOwnProperty.call(OverlayModel.presets, String(name || ""))
  }
  function saveOverlaySettings(changes) {
    var entry = Settings.merge(host.settings, changes)
    if (OverlayModel.readConfig(entry).preset === "custom")
      Object.assign(entry, OverlayModel.customSnapshot(entry))
    entry.id = host.pluginId
    if (Settings.equal(Settings.copy(host.settings), Settings.copy(entry))) return true
    if (!host.shell || typeof host.shell.updateEntryInline !== "function") {
      console.warn("OmaIsland: cannot save seasonal overlay settings")
      return false
    }
    var updated = host.shell.updateEntryInline(entry.id, entry)
    if (updated === false && !Settings.equal(Settings.copy(host.configEntry), Settings.copy(entry))) {
      console.warn("OmaIsland: shell rejected seasonal overlay settings")
      return false
    }
    host.settings = entry
    host.configEntry = entry
    host.savedSettings = Settings.copy(entry)
    host.saveSettingsCache()
    return true
  }
  function syncOverlaySeason() {
    if (!overlayAuto) return
    flushOverlaySliders()
    if (!overlayAuto) return
    var name = OverlayModel.presetForMonth(new Date().getMonth() + 1)
    var patch = OverlayModel.presetChanges(host.settings, name, true)
    if (host.settings.overlayAuto === true && host.settings.overlayPreset === name
        && JSON.stringify(host.settings.overlayItems) === JSON.stringify(patch.overlayItems)
        && Number(host.settings.overlayCount) === patch.overlayCount
        && Number(host.settings.overlaySpeed) === patch.overlaySpeed
        && Number(host.settings.overlaySize) === patch.overlaySize) return
    saveOverlaySettings(patch)
  }
  function setOverlayAuto(enabled) {
    flushOverlaySliders()
    if (!enabled) return saveOverlaySettings({ overlayAuto: false })
    var name = OverlayModel.presetForMonth(new Date().getMonth() + 1)
    var patch = OverlayModel.presetChanges(host.settings, name, true)
    return saveOverlaySettings(patch)
  }
  function selectOverlayPreset(name) {
    var presetName = String(name || "")
    if (!hasPreset(presetName)) return false
    flushOverlaySliders()
    var current = OverlayModel.readConfig(host.settings)
    // Clicking the already chosen preset must not wipe its tuned sliders;
    // Reset is the explicit way back to the defaults.
    if (!current.auto && current.preset === presetName) return true
    return saveOverlaySettings(OverlayModel.presetChanges(host.settings, presetName, false))
  }
  function selectOverlayCustom() {
    flushOverlaySliders()
    var current = OverlayModel.readConfig(host.settings)
    if (!current.auto && current.preset === "custom") return true
    return saveOverlaySettings(OverlayModel.customChanges(host.settings))
  }
  function resetOverlay() {
    overlaySliderSave.stop()
    overlaySliderDraft = ({})
    return saveOverlaySettings(OverlayModel.resetChanges())
  }
  function toggleSeasonalOverlay() {
    return saveOverlaySettings({ overlay: !overlayEnabled })
  }
  function toggleOverlayCatch() {
    return saveOverlaySettings({ overlayCatch: !overlayCatch })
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
        var page = host.overlaySettingsPage()
        if (page) page.scrollToEnd()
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
      var path = overlaySourcePath(host.resolveOverlaySource(item))
      if (path === "") {
        overlayItemInputInvalid = true
        console.warn("OmaIsland: seasonal overlay image path is not a local file: " + item)
        return false
      }
      overlayItemInputInvalid = false
      overlayItemCheck.pendingItem = item
      var page = host.overlaySettingsPage()
      overlayItemCheck.pendingInput = fromInput === true && page ? page.inputText : ""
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
    var changes = OverlayModel.sliderChanges(host.settings, overlaySliderDraft)
    overlaySliderDraft = ({})
    if (Object.keys(changes).length > 0) saveOverlaySettings(changes)
  }
  Timer {
    id: overlaySliderSave
    interval: 180
    repeat: false
    onTriggered: controller.commitOverlaySliders()
  }
  Timer {
    interval: 3600000
    running: controller.overlayAuto
    repeat: true
    triggeredOnStart: true
    onTriggered: controller.syncOverlaySeason()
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
        controller.overlayItemInputInvalid = true
        console.warn("OmaIsland: seasonal overlay image does not exist: " + item)
        return
      }
      var page = controller.host.overlaySettingsPage()
      if (controller.commitOverlayItem(item) && fromInput
          && page && page.inputText === input)
        page.clearInput()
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
      controller.addOverlayItem(path, false)
      overlayFilePicker.running = false
    }
  }
}
