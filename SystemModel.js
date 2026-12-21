// /proc readers for the island's system card. Kept pure so they can be tested
// with node and so the QML never has to spawn `sh`/`awk` just to sample a
// counter.

function cpu(text) {
  var line = String(text || "").split("\n")[0] || ""
  var fields = line.trim().split(/\s+/)
  if (fields.length < 5 || fields[0] !== "cpu") return null
  var total = 0
  for (var i = 1; i < fields.length; i++) total += Number(fields[i]) || 0
  return [total, (Number(fields[4]) || 0) + (Number(fields[5]) || 0)]
}

function cpuUsage(previous, current) {
  if (!previous || !current) return 0
  var elapsed = current[0] - previous[0]
  var idle = current[1] - previous[1]
  return elapsed > 0 ? Math.max(0, Math.min(1, 1 - idle / elapsed)) : 0
}

function memory(text) {
  var total = 0
  var available = -1
  var rows = String(text || "").split("\n")
  for (var i = 0; i < rows.length; i++) {
    var match = rows[i].match(/^(MemTotal|MemAvailable|GPUReclaim):\s+(\d+)\s+kB/)
    if (!match) continue
    if (match[1] === "MemTotal") total = Number(match[2])
    else available = (available < 0 ? 0 : available) + Number(match[2])
  }
  if (total <= 0 || available < 0) return 0
  return Math.max(0, Math.min(100, Math.round((total - available) * 100 / total)))
}

function network(text) {
  var rx = 0
  var tx = 0
  var rows = String(text || "").split("\n")
  for (var i = 2; i < rows.length; i++) {
    var match = rows[i].trim().match(/^([^:]+):\s*(.*)$/)
    if (!match || match[1] === "lo") continue
    var fields = match[2].trim().split(/\s+/)
    rx += Number(fields[0]) || 0
    tx += Number(fields[8]) || 0
  }
  return [rx, tx]
}

function rate(bytes) {
  var value = Number(bytes) || 0
  if (value >= 1048576) return (value / 1048576).toFixed(1) + " MB/s"
  if (value >= 1024) return Math.round(value / 1024) + " KB/s"
  return Math.round(value) + " B/s"
}

// `lsblk -J` flattened to the volumes worth showing: anything carrying a
// filesystem, mounted or not. Parent disks lend their model/transport down
// (a LUKS mapper under its partition reads as the disk it lives on), and a
// container like LUKS itself is skipped in favour of the filesystem inside.
function parseDrives(raw) {
  var parsed = null
  try { parsed = JSON.parse(String(raw || "")) } catch (e) { parsed = null }
  var devices = parsed && Array.isArray(parsed.blockdevices) ? parsed.blockdevices : []
  var out = []
  function visit(dev, inherited) {
    if (!dev) return
    var info = inherited || { model: "", tran: "", rm: false }
    if (dev.type === "disk") {
      info = {
        model: String(dev.model || ""),
        tran: String(dev.tran || ""),
        rm: dev.rm === true
      }
    }
    var children = Array.isArray(dev.children) ? dev.children : []
    var fstype = dev.fstype ? String(dev.fstype) : ""
    var devName = String(dev.name || "")
    if (fstype && children.length === 0 && fstype !== "swap" && devName.indexOf("loop") !== 0) {
      var mounts = (Array.isArray(dev.mountpoints) ? dev.mountpoints : []).filter(function(m) { return !!m })
      var mount = ""
      if (mounts.indexOf("/") >= 0) mount = "/"
      else if (mounts.length) {
        mount = mounts[0]
        for (var i = 1; i < mounts.length; i++)
          if (mounts[i].length < mount.length) mount = mounts[i]
      }
      var pct = null
      if (dev["fsuse%"] !== null && dev["fsuse%"] !== undefined) {
        var parsedPct = parseInt(String(dev["fsuse%"]), 10)
        if (isFinite(parsedPct)) pct = parsedPct
      }
      out.push({
        name: String(dev.name || ""),
        path: String(dev.path || ""),
        size: String(dev.size || ""),
        fstype: fstype,
        used: dev.fsused ? String(dev.fsused) : "",
        avail: dev.fsavail ? String(dev.fsavail) : "",
        pct: pct,
        mounts: mounts,
        mount: mount,
        mounted: mounts.length > 0,
        removable: dev.rm === true || info.rm,
        tran: String(dev.tran || info.tran || ""),
        model: String(dev.model || info.model || "")
      })
    }
    for (var c = 0; c < children.length; c++) visit(children[c], info)
  }
  for (var i = 0; i < devices.length; i++) visit(devices[i], null)
  out.sort(function(a, b) {
    if (a.mounted !== b.mounted) return a.mounted ? -1 : 1
    if (a.mount === "/" && b.mount !== "/") return -1
    if (b.mount === "/" && a.mount !== "/") return 1
    if (a.mount && b.mount) return a.mount.localeCompare(b.mount)
    return a.name.localeCompare(b.name)
  })
  return out
}

// Keep user-entered timer spans bounded before they reach a countdown or a
// systemd command.
var maxDurationMinutes = 24 * 60
function durationMinutes(value) {
  var raw = String(value === null || value === undefined ? "" : value).trim()
  if (!/^\d+$/.test(raw)) return 0
  var n = Number(raw)
  return isFinite(n) && n >= 1 && n <= maxDurationMinutes ? n : 0
}

// Whole seconds still left before an epoch-millisecond deadline; zero when
// there is no deadline or it has already passed.
function secondsUntil(endAt, now) {
  var end = Number(endAt)
  var at = Number(now)
  if (!isFinite(end) || end <= 0 || !isFinite(at) || at <= 0) return 0
  return Math.max(0, Math.round((end - at) / 1000))
}

if (typeof module !== "undefined") {
  module.exports = {
    cpu: cpu, cpuUsage: cpuUsage, memory: memory, network: network, rate: rate,
    parseDrives: parseDrives, durationMinutes: durationMinutes,
    maxDurationMinutes: maxDurationMinutes, secondsUntil: secondsUntil
  }
}
