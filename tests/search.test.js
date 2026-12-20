const test = require("node:test")
const assert = require("node:assert/strict")
const { spawnSync } = require("node:child_process")
const { mkdtempSync, mkdirSync, writeFileSync } = require("node:fs")
const { tmpdir } = require("node:os")
const { join } = require("node:path")

const SCRIPT = join(__dirname, "..", "search.sh")

function fixture() {
  const home = mkdtempSync(join(tmpdir(), "island-search-"))
  mkdirSync(join(home, "Documents"), { recursive: true })
  mkdirSync(join(home, "Projects", "island"), { recursive: true })
  writeFileSync(join(home, "Documents", "qa-needle-document.txt"), "x")
  writeFileSync(join(home, "Projects", "island", "Main.qml"), "x")
  return home
}

function search(home, query, root) {
  const result = spawnSync(SCRIPT, root ? [query, root] : [query], {
    env: { HOME: home, PATH: process.env.PATH || "/usr/bin:/bin" },
    encoding: "utf8"
  })
  assert.equal(result.status, 0, result.stderr)
  return result.stdout.trim().split("\n").filter(Boolean).sort()
}

test("finds a file by name under home", () => {
  const home = fixture()
  assert.deepEqual(search(home, "qa-needle"), [
    "f\t" + join(home, "Documents", "qa-needle-document.txt")
  ])
})

test("a tilde path searches the named directory instead of literal ~", () => {
  const home = fixture()
  assert.deepEqual(search(home, "~/Documents/qa-needle"), [
    "f\t" + join(home, "Documents", "qa-needle-document.txt")
  ])
  assert.ok(search(home, "~/Documents").includes("d\t" + join(home, "Documents")))
})

test("an absolute directory lists itself and its entries, and a bare tilde lists home", () => {
  const home = fixture()
  assert.deepEqual(search(home, join(home, "Projects", "island")), [
    "d\t" + join(home, "Projects", "island"),
    "f\t" + join(home, "Projects", "island", "Main.qml")
  ])
  assert.ok(search(home, "~").includes("d\t" + home))
})

test("an empty query prints nothing", () => {
  const home = fixture()
  assert.deepEqual(search(home, ""), [])
})
