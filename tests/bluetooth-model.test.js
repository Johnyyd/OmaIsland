const test = require("node:test")
const assert = require("node:assert/strict")
const BluetoothModel = require("../BluetoothModel.js")

test("isMacAddress recognizes colon, dash, underscore, dev_ and UUID formats", () => {
  assert.equal(BluetoothModel.isMacAddress("AA:BB:CC:DD:EE:FF"), true)
  assert.equal(BluetoothModel.isMacAddress("aa-bb-cc-dd-ee-ff"), true)
  assert.equal(BluetoothModel.isMacAddress("12_34_56_78_9A_BC"), true)
  assert.equal(BluetoothModel.isMacAddress("dev_AA_BB_CC_DD_EE_FF"), true)
  assert.equal(BluetoothModel.isMacAddress("00001812-0000-1000-8000-00805f9b34fb"), true)

  assert.equal(BluetoothModel.isMacAddress("MX Master 3S"), false)
  assert.equal(BluetoothModel.isMacAddress("WH-1000XM5"), false)
  assert.equal(BluetoothModel.isMacAddress("Logitech M720"), false)
  assert.equal(BluetoothModel.isMacAddress(""), false)
})

test("deviceLabel skips MAC aliases and falls back to deviceName when human-readable", () => {
  assert.equal(
    BluetoothModel.deviceLabel({ address: "AA:BB:CC:DD:EE:FF", name: "AA-BB-CC-DD-EE-FF", deviceName: "" }),
    ""
  )
  assert.equal(
    BluetoothModel.deviceLabel({ address: "AA:BB:CC:DD:EE:FF", name: "", deviceName: "AA:BB:CC:DD:EE:FF" }),
    ""
  )
  assert.equal(
    BluetoothModel.deviceLabel({ address: "AA:BB:CC:DD:EE:FF", name: "AA-BB-CC-DD-EE-FF", deviceName: "Logi M240" }),
    "Logi M240"
  )
  assert.equal(
    BluetoothModel.deviceLabel({ address: "11:22:33:44:55:66", name: "Work Mouse", deviceName: "MX Anywhere 3" }),
    "Work Mouse"
  )
})

test("buildRows hides MAC-address devices and keeps a discovered mouse even with weak RSSI or paused discovery", () => {
  const devices = []
  for (let i = 0; i < 30; i++) {
    const hex = i.toString(16).padStart(2, "0").toUpperCase()
    devices.push({
      address: `AA:BB:CC:DD:EE:${hex}`,
      name: `AA-BB-CC-DD-EE-${hex}`,
      deviceName: "",
      connected: false,
      paired: false,
      bonded: false,
      trusted: false,
      rssi: -45
    })
  }
  devices.push({
    address: "DC:2C:26:11:22:33",
    name: "MX Master 3S",
    deviceName: "MX Master 3S",
    connected: false,
    paired: false,
    bonded: false,
    trusted: false,
    rssi: -90
  })

  // While the Bluetooth menu is scanning, the mouse stays visible even if
  // adapter.discovering momentarily flips to false between scan restarts.
  const rows = BluetoothModel.buildRows(devices, { scanning: true, discovering: false })
  assert.equal(rows.length, 1)
  assert.equal(rows[0].name, "MX Master 3S")
  assert.equal(rows[0].address, "DC:2C:26:11:22:33")
})

test("buildRows hides discovered devices when not scanning/discovering and sorts connected, known, then discovered", () => {
  const devices = [
    { address: "01:02:03:04:05:06", name: "Weak Mouse", rssi: -92 },
    { address: "01:02:03:04:05:07", name: "Strong Keyboard", rssi: -55 },
    { address: "01:02:03:04:05:08", name: "Paired Buds", paired: true, rssi: -70 },
    { address: "01:02:03:04:05:09", name: "Active Headset", connected: true, paired: true, batteryAvailable: true, battery: 0.85 },
    { address: "01:02:03:04:05:0A", name: "Blocked Device", blocked: true, paired: true }
  ]

  const idleRows = BluetoothModel.buildRows(devices, { scanning: false, discovering: false })
  assert.deepEqual(idleRows.map((r) => r.name), ["Active Headset", "Paired Buds"])

  const activeRows = BluetoothModel.buildRows(devices, { scanning: true, discovering: true })
  assert.deepEqual(activeRows.map((r) => r.name), [
    "Active Headset",
    "Paired Buds",
    "Strong Keyboard",
    "Weak Mouse"
  ])
  assert.equal(activeRows[0].battery, 0.85)
})

test("deviceGlyph maps dev.icon and name hints to device-type glyphs", () => {
  assert.equal(BluetoothModel.deviceGlyph({ name: "MX Master", icon: "input-mouse" }), "󰍽")
  assert.equal(BluetoothModel.deviceGlyph({ name: "Keychron", icon: "input-keyboard" }), "󰌌")
  assert.equal(BluetoothModel.deviceGlyph({ name: "WH-1000XM5", icon: "audio-headset" }), "󰋋")
  assert.equal(BluetoothModel.deviceGlyph({ name: "JBL Flip", icon: "audio-speakers" }), "󰓃")
  assert.equal(BluetoothModel.deviceGlyph({ name: "Pixel", icon: "phone" }), "󰏲")
  assert.equal(BluetoothModel.deviceGlyph({ name: "DualSense", icon: "input-gaming" }), "󰊴")
  assert.equal(BluetoothModel.deviceGlyph({ name: "Logitech Mouse", icon: "" }), "󰍽")
  assert.equal(BluetoothModel.deviceGlyph({ name: "Unknown Gadget", icon: "", connected: true }), "󰂱")
  assert.equal(BluetoothModel.deviceGlyph({ name: "Unknown Gadget", icon: "", connected: false }), "󰂯")
})

test("buildRows prioritizes pinned devices, recently used devices, and peripherals", () => {
  const devices = [
    { address: "01:02:03:04:05:01", name: "Phone", icon: "phone", paired: true },
    { address: "01:02:03:04:05:02", name: "Old Mouse", icon: "input-mouse", paired: true },
    { address: "01:02:03:04:05:03", name: "Recent Headset", icon: "audio-headset", paired: true },
    { address: "01:02:03:04:05:04", name: "Pinned Keyboard", icon: "input-keyboard", paired: true },
    { address: "01:02:03:04:05:05", name: "Active Speaker", icon: "audio-speakers", paired: true, connected: true }
  ]

  const rows = BluetoothModel.buildRows(devices, {
    scanning: false,
    discovering: false,
    pinnedAddresses: ["01-02-03-04-05-04"],
    recentAt: { "01:02:03:04:05:03": 1700000200, "01:02:03:04:05:01": 1700000100 }
  })

  assert.deepEqual(rows.map((r) => r.name), [
    "Active Speaker",
    "Pinned Keyboard",
    "Recent Headset",
    "Phone",
    "Old Mouse"
  ])
  assert.equal(rows[1].pinned, true)
  assert.equal(rows[1].glyph, "󰌌")
})
