// Helpers for the network menu's live facts: which interface carries the
// default route, each interface's addresses, NetworkManager's active
// connection profiles, and Tailscale's state. Everything here parses the
// bounded output of network-info.sh; kept pure so node can test it.

function parseJson(value) {
  if (Array.isArray(value)) return value
  var text = String(value || "").trim()
  if (text === "") return null
  try { return JSON.parse(text) } catch (e) { return null }
}

function routeFamily(route) {
  var hay = String(route.gateway || "") + " " + String(route.prefsrc || "") + " " + String(route.dst || "")
  return hay.indexOf(":") >= 0 ? "inet6" : "inet"
}

// `ip -j route show default`: the lowest metric wins, IPv4 before IPv6.
function parseUplink(routesRaw, addresses) {
  var routes = parseJson(routesRaw)
  var addrMap = addresses && typeof addresses === "object" ? addresses : {}
  var empty = { iface: "", gateway: "", local: "", metric: -1, family: "", isDefault: false }
  if (!Array.isArray(routes)) return empty
  var list = []
  for (var i = 0; i < routes.length; i++) {
    var r = routes[i]
    if (!r || !r.dev) continue
    var metric = Number(r.metric)
    list.push({
      iface: String(r.dev),
      gateway: String(r.gateway || ""),
      local: String(r.prefsrc || ""),
      metric: isFinite(metric) ? metric : 0,
      family: routeFamily(r),
      dst: String(r.dst || "default")
    })
  }
  list.sort(function(a, b) {
    if (a.family !== b.family) return a.family === "inet" ? -1 : 1
    return a.metric - b.metric
  })
  if (!list.length) return empty
  var best = list[0]
  var byIface = addrMap[best.iface] || {}
  return {
    iface: best.iface,
    gateway: best.gateway,
    local: best.local || String(byIface.ipv4 || ""),
    metric: best.metric,
    family: best.family,
    isDefault: true
  }
}

// `ip -j addr show`: first global IPv4 and global IPv6 address per interface.
function parseAddresses(raw) {
  var interfaces = parseJson(raw)
  var out = {}
  if (!Array.isArray(interfaces)) return out
  for (var i = 0; i < interfaces.length; i++) {
    var iface = interfaces[i]
    if (!iface || !iface.ifname) continue
    var entry = { ipv4: "", ipv6: "" }
    var infos = Array.isArray(iface.addr_info) ? iface.addr_info : []
    for (var j = 0; j < infos.length; j++) {
      var info = infos[j]
      if (!info || !info.local || info.scope !== "global") continue
      if (info.family === "inet" && !entry.ipv4) entry.ipv4 = String(info.local)
      else if (info.family === "inet6" && !entry.ipv6) entry.ipv6 = String(info.local)
    }
    out[String(iface.ifname)] = entry
  }
  return out
}

function splitEscapedColon(line) {
  var parts = []
  var current = ""
  for (var i = 0; i < line.length; i++) {
    var ch = line.charAt(i)
    if (ch === "\\" && i + 1 < line.length) {
      current += line.charAt(i + 1)
      i++
    } else if (ch === ":") {
      parts.push(current)
      current = ""
    } else {
      current += ch
    }
  }
  parts.push(current)
  return parts
}

// `nmcli -t -f NAME,DEVICE,TYPE connection show --active`. Names may carry
// escaped colons, so the type and device come off the end of each line.
function parseConnections(raw) {
  var out = []
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (!line) continue
    var parts = splitEscapedColon(line)
    if (parts.length < 3) continue
    out.push({
      name: parts.slice(0, parts.length - 2).join(":"),
      device: parts[parts.length - 2],
      type: parts[parts.length - 1]
    })
  }
  return out
}

// The first active Ethernet and Wi-Fi profiles: what route-metric tweaks
// should name. Pure lookup so the QML never fishes through wrapper objects.
function preferLinks(connections) {
  var links = { wiredCon: "", wiredDev: "", wifiCon: "", wifiDev: "" }
  var list = Array.isArray(connections) ? connections : []
  for (var i = 0; i < list.length; i++) {
    var c = list[i]
    if (!c) continue
    if (!links.wiredCon && c.type === "802-3-ethernet") {
      links.wiredCon = String(c.name || "")
      links.wiredDev = String(c.device || "")
    } else if (!links.wifiCon && c.type === "802-11-wireless") {
      links.wifiCon = String(c.name || "")
      links.wifiDev = String(c.device || "")
    }
    if (links.wiredCon && links.wifiCon) break
  }
  return links
}

function isIpv4(value) {
  return /^\d+\.\d+\.\d+\.\d+$/.test(String(value || ""))
}

// `tailscale status --json` plus `tailscale debug prefs`: prefs are where a
// requested exit node lives; the status itself only carries our own IPs.
function parseTailscale(statusRaw, prefsRaw) {
  var absent = { present: false, running: false, online: false, state: "", ip: "", hostname: "", exitNode: false }
  var status = parseJson(statusRaw)
  if (!status || typeof status !== "object") return absent
  var self = status.Self && typeof status.Self === "object" ? status.Self : {}
  var prefs = parseJson(prefsRaw)
  if (!prefs || typeof prefs !== "object") prefs = {}
  var ips = Array.isArray(self.TailscaleIPs) ? self.TailscaleIPs
    : (Array.isArray(status.TailscaleIPs) ? status.TailscaleIPs : [])
  var ip = ""
  for (var i = 0; i < ips.length; i++) {
    if (isIpv4(ips[i])) { ip = String(ips[i]); break }
  }
  var state = String(status.BackendState || "")
  return {
    present: true,
    running: state === "Running" && prefs.LoggedOut !== true,
    online: self.Online === true,
    state: state,
    ip: ip,
    hostname: String(self.HostName || ""),
    exitNode: !!(prefs.ExitNodeID || prefs.ExitNodeIP || self.ExitNode === true)
  }
}

var SECTION_MARKERS = ["ROUTEJSON", "ADDRJSON", "CONNS", "TSJSON", "TSPREFS"]

// network-info.sh prints each payload behind a marker line.
function parseNetworkInfo(raw) {
  var sections = {}
  var current = ""
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (SECTION_MARKERS.indexOf(line) >= 0) {
      current = line
      sections[current] = []
    } else if (current) {
      sections[current].push(line)
    }
  }
  function section(name) { return (sections[name] || []).join("\n").trim() }
  var addresses = parseAddresses(section("ADDRJSON"))
  return {
    uplink: parseUplink(section("ROUTEJSON"), addresses),
    addresses: addresses,
    connections: parseConnections(section("CONNS")),
    tailscale: parseTailscale(section("TSJSON"), section("TSPREFS"))
  }
}

if (typeof module !== "undefined") {
  module.exports = {
    parseJson: parseJson,
    parseUplink: parseUplink,
    parseAddresses: parseAddresses,
    parseConnections: parseConnections,
    preferLinks: preferLinks,
    parseTailscale: parseTailscale,
    parseNetworkInfo: parseNetworkInfo
  }
}
