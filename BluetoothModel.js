function isMacAddress(value) {
  var s = String(value || "").trim()
  if (s === "") return false
  return /^(?:[0-9a-fA-F]{2}[:_-]){5}[0-9a-fA-F]{2}$/.test(s)
    || /^dev_(?:[0-9a-fA-F]{2}_){5}[0-9a-fA-F]{2}$/i.test(s)
    || /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/.test(s)
}

function normalizeMac(value) {
  return String(value || "").trim().replace(/[:_-]/g, "").toUpperCase()
}

function normalizeAddress(value) {
  var hex = normalizeMac(value)
  if (!/^[0-9A-F]{12}$/.test(hex)) return String(value || "").trim().toUpperCase()
  return hex.match(/.{2}/g).join(":")
}

function isHumanName(candidate, address) {
  var s = String(candidate || "").trim()
  if (s === "") return false
  if (isMacAddress(s)) return false
  var addrNorm = normalizeMac(address)
  if (addrNorm !== "" && normalizeMac(s) === addrNorm) return false
  return true
}

function deviceLabel(dev) {
  if (!dev) return ""
  var addr = String(dev.address || "")
  var candidates = [dev.name, dev.deviceName]
  for (var i = 0; i < candidates.length; i++) {
    var c = String(candidates[i] || "").trim()
    if (isHumanName(c, addr)) return c
  }
  return ""
}

function deviceCategory(dev) {
  if (!dev) return "other"
  var icon = String(dev.icon || "").trim().toLowerCase()
  if (icon === "input-mouse" || icon === "input-touchpad") return "mouse"
  if (icon === "input-keyboard") return "keyboard"
  if (icon === "audio-headset" || icon === "audio-headphones") return "headset"
  if (icon === "audio-card" || icon === "audio-speakers" || icon === "multimedia-player") return "speaker"
  if (icon === "input-gaming") return "gamepad"
  if (icon === "input-tablet" || icon === "input-dialpad") return "pen"
  if (icon === "phone") return "phone"
  if (icon === "tablet") return "tablet"
  if (icon === "computer" || icon === "laptop" || icon === "desktop") return "computer"
  if (icon === "camera-photo" || icon === "camera-video") return "camera"
  if (icon === "printer") return "printer"
  if (icon === "tv" || icon === "video-display") return "display"

  // Fallback to unambiguous name keywords when BlueZ has not yet populated icon.
  var label = deviceLabel(dev).toLowerCase()
  if (/\b(mouse|trackpad|touchpad|trackball)\b/.test(label)) return "mouse"
  if (/\bkeyboard\b/.test(label)) return "keyboard"
  if (/\b(headset|headphones|airpods|earbuds)\b/.test(label)) return "headset"
  if (/\bspeaker(s)?\b/.test(label)) return "speaker"
  if (/\b(gamepad|controller)\b/.test(label)) return "gamepad"
  if (/\b(iphone|phone)\b/.test(label)) return "phone"
  if (/\bipad\b/.test(label)) return "tablet"
  return "other"
}

var CATEGORY_GLYPHS = {
  mouse: "󰍽",
  keyboard: "󰌌",
  headset: "󰋋",
  speaker: "󰓃",
  gamepad: "󰊴",
  pen: "󰏪",
  phone: "󰏲",
  tablet: "󰓶",
  computer: "󰌢",
  camera: "󰄀",
  printer: "󰐪",
  display: "󰍹"
}

function deviceGlyph(dev) {
  var cat = deviceCategory(dev)
  if (CATEGORY_GLYPHS[cat]) return CATEGORY_GLYPHS[cat]
  return dev && dev.connected ? "󰂱" : "󰂯"
}

function isPeripheralCategory(category) {
  return category === "mouse"
    || category === "keyboard"
    || category === "headset"
    || category === "speaker"
    || category === "gamepad"
    || category === "pen"
}

function isKnown(dev) {
  return !!(dev && (dev.paired || dev.bonded || dev.trusted))
}

function buildRows(devices, options) {
  var opts = options || {}
  var showDiscovered = !!(opts.scanning || opts.discovering)
  var maxRows = opts.maxRows > 0 ? Number(opts.maxRows) : 50
  var pinnedSet = {}
  if (Array.isArray(opts.pinnedAddresses)) {
    for (var pi = 0; pi < opts.pinnedAddresses.length; pi++) {
      var pa = normalizeAddress(opts.pinnedAddresses[pi])
      if (pa !== "") pinnedSet[pa] = true
    }
  }
  var recentMap = (opts.recentAt && typeof opts.recentAt === "object") ? opts.recentAt : {}
  var count = devices && devices.length ? devices.length : 0
  var rows = []
  for (var i = 0; i < count; i++) {
    var d = devices[i]
    if (!d || d.blocked) continue
    var known = isKnown(d)
    if (!d.connected && !known && !showDiscovered) continue
    var label = deviceLabel(d)
    if (label === "") continue
    var addr = String(d.address || "")
    var normAddr = normalizeAddress(addr)
    var rssi = d.rssi !== undefined && d.rssi !== null && isFinite(Number(d.rssi))
      ? Number(d.rssi)
      : null
    var category = deviceCategory(d)
    var rawRecent = normAddr !== "" ? Number(recentMap[normAddr]) : 0
    rows.push({
      address: addr,
      name: label,
      glyph: deviceGlyph(d),
      category: category,
      peripheral: isPeripheralCategory(category),
      connected: !!d.connected,
      known: known,
      pinned: !!(normAddr !== "" && pinnedSet[normAddr]),
      lastUsed: isFinite(rawRecent) && rawRecent > 0 ? rawRecent : 0,
      trusted: !!(d.trusted || d.bonded),
      battery: d.batteryAvailable ? Number(d.battery) : -1,
      rssi: rssi
    })
  }
  rows.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.pinned !== b.pinned) return a.pinned ? -1 : 1
    if (a.known !== b.known) return a.known ? -1 : 1
    if (a.known && b.known) {
      if (a.lastUsed !== b.lastUsed) return b.lastUsed - a.lastUsed
      if (a.peripheral !== b.peripheral) return a.peripheral ? -1 : 1
    }
    if (!a.connected && !a.known && !b.connected && !b.known) {
      if (a.rssi !== null && b.rssi !== null && a.rssi !== b.rssi) return b.rssi - a.rssi
      if (a.rssi !== null && b.rssi === null) return -1
      if (a.rssi === null && b.rssi !== null) return 1
    }
    return a.name.localeCompare(b.name)
  })
  return rows.slice(0, maxRows)
}

if (typeof module !== "undefined") {
  module.exports = {
    isMacAddress: isMacAddress,
    normalizeAddress: normalizeAddress,
    isHumanName: isHumanName,
    deviceLabel: deviceLabel,
    deviceCategory: deviceCategory,
    deviceGlyph: deviceGlyph,
    isKnown: isKnown,
    buildRows: buildRows
  }
}
