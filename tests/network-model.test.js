const test = require("node:test")
const assert = require("node:assert/strict")
const Net = require("../NetworkModel.js")

test("parseUplink picks the lowest metric route and fills in the local address", () => {
  const routes = JSON.stringify([
    { dst: "default", gateway: "172.16.0.1", dev: "wlp3s0", prefsrc: "172.16.104.161", metric: 600 },
    { dst: "default", gateway: "10.38.151.25", dev: "enp0s20u4", prefsrc: "10.38.151.1", metric: 100 }
  ])
  const up = Net.parseUplink(routes, {})
  assert.deepEqual(up, {
    iface: "enp0s20u4", gateway: "10.38.151.25", local: "10.38.151.1",
    metric: 100, family: "inet", isDefault: true
  })
})

test("parseUplink falls back to the interface address without prefsrc", () => {
  const routes = JSON.stringify([{ dst: "default", gateway: "192.168.1.1", dev: "enp1s0", metric: 100 }])
  const up = Net.parseUplink(routes, { enp1s0: { ipv4: "192.168.1.20", ipv6: "" } })
  assert.equal(up.local, "192.168.1.20")
  assert.equal(up.isDefault, true)
})

test("parseUplink prefers IPv4 and reports empty when there is no default route", () => {
  const routes = JSON.stringify([
    { dst: "default", gateway: "fe80::1", dev: "wlp3s0", prefsrc: "fd00::2", metric: 100 },
    { dst: "default", gateway: "192.168.1.1", dev: "wlp3s0", prefsrc: "192.168.1.20", metric: 900 }
  ])
  assert.equal(Net.parseUplink(routes, {}).family, "inet")
  assert.equal(Net.parseUplink("[]", {}).isDefault, false)
  assert.equal(Net.parseUplink("not json", {}).iface, "")
  assert.equal(Net.parseUplink(null, null).metric, -1)
})

test("parseAddresses keeps global addresses and skips link-local IPv6", () => {
  const raw = JSON.stringify([
    { ifname: "enp0s20u4", addr_info: [
      { family: "inet", local: "10.38.151.1", scope: "global" },
      { family: "inet6", local: "fe80::1", scope: "link" }
    ] },
    { ifname: "wlp3s0", addr_info: [
      { family: "inet6", local: "fe80::2", scope: "link" },
      { family: "inet6", local: "fd00::2", scope: "global" },
      { family: "inet", local: "127.0.0.1", scope: "host" }
    ] }
  ])
  assert.deepEqual(Net.parseAddresses(raw), {
    enp0s20u4: { ipv4: "10.38.151.1", ipv6: "" },
    wlp3s0: { ipv4: "", ipv6: "fd00::2" }
  })
  assert.deepEqual(Net.parseAddresses(""), {})
})

test("parseConnections unescapes colons in profile names", () => {
  const raw = "Wired connection 2:enp0s20u4:802-3-ethernet\nFoo\\:Bar:wlp3s0:802-11-wireless\nlo:lo:loopback"
  const conns = Net.parseConnections(raw)
  assert.deepEqual(conns[0], { name: "Wired connection 2", device: "enp0s20u4", type: "802-3-ethernet" })
  assert.deepEqual(conns[1], { name: "Foo:Bar", device: "wlp3s0", type: "802-11-wireless" })
  assert.deepEqual(Net.parseConnections(""), [])
})

test("preferLinks returns the active wired and wireless profiles", () => {
  const links = Net.preferLinks([
    { name: "tailscale0", device: "tailscale0", type: "tun" },
    { name: "HUIT_SV", device: "wlp3s0", type: "802-11-wireless" },
    { name: "Wired connection 2", device: "enp0s20u4", type: "802-3-ethernet" }
  ])
  assert.deepEqual(links, {
    wiredCon: "Wired connection 2", wiredDev: "enp0s20u4",
    wifiCon: "HUIT_SV", wifiDev: "wlp3s0"
  })
  assert.deepEqual(Net.preferLinks(null), { wiredCon: "", wiredDev: "", wifiCon: "", wifiDev: "" })
})

test("parseTailscale reports running state, IPv4 address and requested exit node", () => {
  const status = JSON.stringify({
    BackendState: "Running",
    Self: { HostName: "omarchy", Online: true, ExitNode: false, TailscaleIPs: ["100.93.210.31", "fd7a:115c:a1e0::1"] }
  })
  const running = Net.parseTailscale(status, JSON.stringify({ ExitNodeID: "n123", WantRunning: true }))
  assert.deepEqual(running, {
    present: true, running: true, online: true, state: "Running",
    ip: "100.93.210.31", hostname: "omarchy", exitNode: true
  })
  const stopped = Net.parseTailscale(JSON.stringify({
    BackendState: "Stopped", Self: { HostName: "omarchy", Online: false, TailscaleIPs: ["100.93.210.31"] }
  }), JSON.stringify({ LoggedOut: false }))
  assert.equal(stopped.present, true)
  assert.equal(stopped.running, false)
  assert.equal(stopped.exitNode, false)
  const loggedOut = Net.parseTailscale(status, JSON.stringify({ LoggedOut: true, ExitNodeIP: "100.1.2.3" }))
  assert.equal(loggedOut.running, false)
  assert.equal(loggedOut.exitNode, true)
  assert.equal(Net.parseTailscale("", "").present, false)
  assert.equal(Net.parseTailscale("not json", null).present, false)
})

test("parseNetworkInfo splits the marker sections from network-info.sh", () => {
  const raw = [
    "ROUTEJSON",
    JSON.stringify([{ dst: "default", gateway: "10.0.0.1", dev: "enp1s0", prefsrc: "10.0.0.2", metric: 100 }]),
    "ADDRJSON",
    JSON.stringify([{ ifname: "enp1s0", addr_info: [{ family: "inet", local: "10.0.0.2", scope: "global" }] }]),
    "CONNS",
    "Wired connection 1:enp1s0:802-3-ethernet",
    "TSJSON",
    "{",
    '  "BackendState": "Running",',
    '  "Self": { "HostName": "box", "Online": true, "TailscaleIPs": ["100.64.0.1"] }',
    "}",
    "TSPREFS",
    JSON.stringify({ ExitNodeID: "" })
  ].join("\n")
  const info = Net.parseNetworkInfo(raw)
  assert.equal(info.uplink.iface, "enp1s0")
  assert.equal(info.uplink.gateway, "10.0.0.1")
  assert.equal(info.addresses.enp1s0.ipv4, "10.0.0.2")
  assert.deepEqual(info.connections[0], { name: "Wired connection 1", device: "enp1s0", type: "802-3-ethernet" })
  assert.equal(info.tailscale.running, true)
  assert.equal(info.tailscale.ip, "100.64.0.1")
  assert.equal(info.tailscale.exitNode, false)
})

test("parseNetworkInfo tolerates a completely empty snapshot", () => {
  const info = Net.parseNetworkInfo("")
  assert.equal(info.uplink.isDefault, false)
  assert.deepEqual(info.connections, [])
  assert.equal(info.tailscale.present, false)
})
