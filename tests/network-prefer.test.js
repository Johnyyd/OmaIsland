const test = require("node:test")
const assert = require("node:assert/strict")
const { execFileSync } = require("node:child_process")
const { mkdtempSync, mkdirSync, writeFileSync, chmodSync, readFileSync, rmSync } = require("node:fs")
const { tmpdir } = require("node:os")
const { join } = require("node:path")

const SCRIPT = join(__dirname, "..", "network-prefer.sh")

function makeNmcliFixture() {
  const root = mkdtempSync(join(tmpdir(), "island-net-prefer-"))
  const bin = join(root, "bin")
  const log = join(root, "nmcli.log")
  mkdirSync(bin, { recursive: true })
  writeFileSync(log, "")
  const nmcli = join(bin, "nmcli")
  writeFileSync(nmcli, [
    "#!/bin/bash",
    "IFS='|'",
    `printf '%s\\n' "$*" >> "${log}"`,
    "exit 0",
    ""
  ].join("\n"))
  chmodSync(nmcli, 0o755)
  return {
    root,
    log,
    env: { ...process.env, PATH: `${bin}:${process.env.PATH}` }
  }
}

test("pins wired metric below wifi when mode is on", () => {
  const fx = makeNmcliFixture()
  try {
    execFileSync("bash", [SCRIPT, "on", "Wired connection 1", "enp0s3", "HomeWiFi", "wlan0"], {
      env: fx.env
    })
    const calls = readFileSync(fx.log, "utf8").trim().split("\n")
    assert.deepEqual(calls, [
      "connection|modify|Wired connection 1|ipv4.route-metric|100|ipv6.route-metric|100",
      "device|reapply|enp0s3",
      "connection|modify|HomeWiFi|ipv4.route-metric|600|ipv6.route-metric|600",
      "device|reapply|wlan0"
    ])
  } finally {
    rmSync(fx.root, { recursive: true, force: true })
  }
})

test("clears route metrics when mode is off and skips empty connections or devices", () => {
  const fx = makeNmcliFixture()
  try {
    execFileSync("bash", [SCRIPT, "off", "", "enp0s3", "HomeWiFi", ""], {
      env: fx.env
    })
    const calls = readFileSync(fx.log, "utf8").trim().split("\n")
    assert.deepEqual(calls, [
      "connection|modify|HomeWiFi|ipv4.route-metric||ipv6.route-metric|"
    ])
  } finally {
    rmSync(fx.root, { recursive: true, force: true })
  }
})
