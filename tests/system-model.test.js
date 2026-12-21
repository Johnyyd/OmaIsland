const test = require("node:test")
const assert = require("node:assert/strict")
const System = require("../SystemModel.js")

test("reads aggregate CPU counters and computes usage", () => {
  assert.deepEqual(System.cpu("cpu  100 0 50 800 50 0 0 0 0 0\ncpu0 1 2 3 4 5 6 7 8 9 9\n"), [1000, 850])
  assert.equal(System.cpu("intr 1\n"), null)
  assert.ok(Math.abs(System.cpuUsage([1000, 850], [2000, 1700]) - 0.15) < 1e-9)
  assert.equal(System.cpuUsage(null, [2000, 1700]), 0)
})

test("reports used memory from MemTotal and MemAvailable", () => {
  assert.equal(System.memory("MemTotal:        1000 kB\nMemAvailable:     250 kB\nSwapTotal: 1 kB\n"), 75)
  assert.equal(System.memory("MemTotal: 1000 kB\nMemAvailable: 1000 kB\n"), 0)
  assert.equal(System.memory(""), 0)
})

test("sums every non-loopback interface for network totals", () => {
  const table = "Inter-|   Receive                                                |  Transmit\n"
    + " face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed\n"
    + "    lo: 999 0 0 0 0 0 0 0 999 0 0 0 0 0 0 0\n"
    + " wlan0: 100 0 0 0 0 0 0 0 40 0 0 0 0 0 0 0\n"
    + " eth0: 200 0 0 0 0 0 0 0 60 0 0 0 0 0 0 0\n"
  assert.deepEqual(System.network(table), [300, 100])
})

test("formats transfer rates the way the card shows them", () => {
  assert.equal(System.rate(512), "512 B/s")
  assert.equal(System.rate(2048), "2 KB/s")
  assert.equal(System.rate(5 * 1048576), "5.0 MB/s")
})

test("parseDrives flattens lsblk to filesystems, mounted first with / leading", () => {
  const raw = JSON.stringify({
    blockdevices: [
      { name: "sda", path: "/dev/sda", size: "223.6G", fstype: null, rm: false, type: "disk", model: "KINGSTON A", tran: "sata", children: [
        { name: "sda1", path: "/dev/sda1", size: "2G", fstype: "vfat", fsused: null, fsavail: null, "fsuse%": null, mountpoints: [], rm: false, type: "part", children: [] },
        { name: "sda2", path: "/dev/sda2", size: "221.6G", fstype: "btrfs", fsused: null, fsavail: null, "fsuse%": null, mountpoints: [null], rm: false, type: "part", children: [] }
      ] },
      { name: "sdb", path: "/dev/sdb", size: "223.6G", fstype: null, rm: false, type: "disk", model: "WD Green", tran: "sata", children: [
        { name: "sdb1", path: "/dev/sdb1", size: "2G", fstype: "vfat", fsused: "570.4M", fsavail: "1.4G", "fsuse%": "28%", mountpoints: ["/boot"], rm: false, type: "part", children: [] },
        { name: "sdb2", path: "/dev/sdb2", size: "221.6G", fstype: "crypto_LUKS", fsused: null, fsavail: null, "fsuse%": null, mountpoints: [], rm: false, type: "part", children: [
          { name: "root", path: "/dev/mapper/root", size: "221.6G", fstype: "btrfs", fsused: "123.7G", fsavail: "87.3G", "fsuse%": "56%", mountpoints: ["/var/log", "/home", "/"], rm: false, type: "crypt", children: [] }
        ] }
      ] },
      { name: "sdc", path: "/dev/sdc", size: "57.2G", fstype: null, rm: true, type: "disk", model: "Flash Disk", tran: "usb", children: [
        { name: "sdc1", path: "/dev/sdc1", size: "57.2G", fstype: "exfat", fsused: "9.1G", fsavail: "48.1G", "fsuse%": "16%", mountpoints: ["/run/media/user/USB"], rm: true, type: "part", children: [] }
      ] },
      { name: "zram0", path: "/dev/zram0", size: "7.8G", fstype: "swap", fsused: "1.1G", fsavail: null, "fsuse%": null, mountpoints: ["[SWAP]"], rm: false, type: "disk", model: null, tran: null, children: [] },
      { name: "loop0", path: "/dev/loop0", size: "91.3M", fstype: "squashfs", fsused: "91.3M", fsavail: null, "fsuse%": "100%", mountpoints: ["/snap/foo/1"], rm: false, type: "loop", model: null, tran: null, children: [] }
    ]
  })
  const drives = System.parseDrives(raw)
  assert.deepEqual(drives.map(d => d.name), ["root", "sdb1", "sdc1", "sda1", "sda2"])
  const rootDev = drives[0]
  assert.equal(rootDev.mount, "/")
  assert.equal(rootDev.mounted, true)
  assert.equal(rootDev.pct, 56)
  assert.equal(rootDev.used, "123.7G")
  assert.equal(rootDev.avail, "87.3G")
  assert.equal(rootDev.model, "WD Green")
  assert.equal(rootDev.tran, "sata")
  assert.equal(drives[2].removable, true)
  assert.equal(drives[2].tran, "usb")
  assert.equal(drives[3].mounted, false)
  assert.equal(drives[3].pct, null)
  assert.equal(drives[3].model, "KINGSTON A")
})

test("parseDrives tolerates empty and malformed output", () => {
  assert.deepEqual(System.parseDrives(""), [])
  assert.deepEqual(System.parseDrives("not json"), [])
  assert.deepEqual(System.parseDrives(null), [])
  assert.deepEqual(System.parseDrives("{}"), [])
})

test("durationMinutes accepts whole minutes from one minute through 24 hours", () => {
  assert.equal(System.durationMinutes(1), 1)
  assert.equal(System.durationMinutes("45"), 45)
  assert.equal(System.durationMinutes("1440"), 1440)
  assert.equal(System.durationMinutes(0), 0)
  assert.equal(System.durationMinutes("1441"), 0)
  assert.equal(System.durationMinutes("1.5"), 0)
  assert.equal(System.durationMinutes("-1"), 0)
  assert.equal(System.durationMinutes("1e2"), 0)
  assert.equal(System.durationMinutes("abc"), 0)
  assert.equal(System.durationMinutes(null), 0)
})

test("secondsUntil counts down and clamps at zero", () => {
  assert.equal(System.secondsUntil(1_000_000, 940_000), 60)
  assert.equal(System.secondsUntil(1_000_000, 1_000_000), 0)
  assert.equal(System.secondsUntil(1_000_000, 1_100_000), 0)
  assert.equal(System.secondsUntil(0, 1_000), 0)
  assert.equal(System.secondsUntil("bad", 1_000), 0)
})
