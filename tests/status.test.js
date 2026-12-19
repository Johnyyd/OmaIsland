const test = require("node:test")
const assert = require("node:assert/strict")
const { execFileSync } = require("node:child_process")
const { mkdtempSync, mkdirSync, writeFileSync, readFileSync, chmodSync, rmSync } = require("node:fs")
const { tmpdir } = require("node:os")
const { join } = require("node:path")

const SCRIPT = join(__dirname, "..", "status.sh")

function makeStubBin(stubs) {
  const root = mkdtempSync(join(tmpdir(), "island-status-"))
  const bin = join(root, "bin")
  mkdirSync(bin, { recursive: true })
  for (const [name, body] of Object.entries(stubs)) {
    const file = join(bin, name)
    writeFileSync(file, `#!/bin/bash\n${body}\n`)
    chmodSync(file, 0o755)
  }
  return {
    root,
    env: { ...process.env, PATH: `${bin}:${process.env.PATH}`, DATE_LOG: join(root, "date.log") }
  }
}

test("reports active status values and formatted world-clock timezones", () => {
  const fx = makeStubBin({
    "omarchy-capture-screenrecording": "exit 0",
    "omarchy-reminder": 'echo \'{"count": 3}\'',
    "omarchy-shell": 'echo "on"',
    "omarchy": [
      'if [ "$1" = "toggle" ] && [ "$2" = "nightlight" ]; then echo \'{"enabled": true}\'; fi',
      'if [ "$1" = "toggle" ] && [ "$2" = "idle" ]; then echo \'{"enabled": true}\'; fi'
    ].join("\n"),
    "date": [
      'printf "%s\\n" "$TZ" >> "$DATE_LOG"',
      'case "$TZ" in UTC) printf "12:34|+0000" ;; Asia/Tokyo) printf "21:34|+0900" ;; esac'
    ].join("\n")
  })
  try {
    const dateLog = join(fx.root, "date.log")
    const out = execFileSync("bash", [SCRIPT, "UTC", "Asia/Tokyo"], {
      env: fx.env,
      encoding: "utf8"
    })
    const lines = out.trim().split("\n")
    assert.equal(lines[0], "rec=1")
    assert.equal(lines[1], "rem=3")
    assert.equal(lines[2], "dnd=on")
    assert.equal(lines[3], "night=true")
    assert.equal(lines[4], "awake=true")
    assert.equal(lines[5], "tz=12:34|+0000")
    assert.equal(lines[6], "tz=21:34|+0900")
    assert.deepEqual(readFileSync(dateLog, "utf8").trim().split("\n"), ["UTC", "Asia/Tokyo"])
  } finally {
    rmSync(fx.root, { recursive: true, force: true })
  }
})

test("falls back to safe defaults when omarchy status commands fail", () => {
  const fx = makeStubBin({
    "omarchy-capture-screenrecording": "exit 1",
    "omarchy-reminder": "exit 1",
    "omarchy-shell": "exit 1",
    "omarchy": "exit 1"
  })
  try {
    const out = execFileSync("bash", [SCRIPT], {
      env: fx.env,
      encoding: "utf8"
    })
    assert.deepEqual(out.trim().split("\n"), [
      "rec=0",
      "rem=0",
      "dnd=off",
      "night=false",
      "awake=false"
    ])
  } finally {
    rmSync(fx.root, { recursive: true, force: true })
  }
})
