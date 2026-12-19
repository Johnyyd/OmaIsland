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

function isKnown(dev) {
  return !!(dev && (dev.paired || dev.bonded || dev.trusted))
}

function buildRows(devices, options) {
  var opts = options || {}
  var showDiscovered = !!(opts.scanning || opts.discovering)
  var maxRows = opts.maxRows > 0 ? Number(opts.maxRows) : 50
  var count = devices && devices.length ? devices.length : 0
  var rows = []
  for (var i = 0; i < count; i++) {
    var d = devices[i]
    if (!d || d.blocked) continue
    var known = isKnown(d)
    if (!d.connected && !known && !showDiscovered) continue
    var label = deviceLabel(d)
    if (label === "") continue
    var rssi = d.rssi !== undefined && d.rssi !== null && isFinite(Number(d.rssi))
      ? Number(d.rssi)
      : null
    rows.push({
      address: String(d.address || ""),
      name: label,
      connected: !!d.connected,
      known: known,
      trusted: !!(d.trusted || d.bonded),
      battery: d.batteryAvailable ? Number(d.battery) : -1,
      rssi: rssi
    })
  }
  rows.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.known !== b.known) return a.known ? -1 : 1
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
    isHumanName: isHumanName,
    deviceLabel: deviceLabel,
    isKnown: isKnown,
    buildRows: buildRows
  }
}
