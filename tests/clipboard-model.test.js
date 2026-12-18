const test = require("node:test")
const assert = require("node:assert/strict")
const Clipboard = require("../ClipboardModel.js")

test("parses the plugin history, dropping unusable rows but keeping file indexes", () => {
  const raw = JSON.stringify([
    { type: "text", text: "newest copy" },
    { type: "text", text: "   " },
    "a bare string the plugin never writes",
    { type: "image", path: "/home/u/.local/state/omarchy/clipboard-images/a.png", mime: "image/png" },
    { type: "image", path: "" },
    { type: "text", text: "oldest copy" }
  ])
  const rows = Clipboard.parseHistory(raw, 0)
  assert.deepEqual(rows.map(r => [r.index, r.type]), [[0, "text"], [3, "image"], [5, "text"]])
  assert.equal(rows[1].mime, "image/png")
  assert.deepEqual(Clipboard.parseHistory("", 10), [])
  assert.deepEqual(Clipboard.parseHistory("not json", 10), [])
  assert.deepEqual(Clipboard.parseHistory("{}", 10), [])
})

test("caps the parsed list and cuts very long texts", () => {
  const many = JSON.stringify(Array.from({ length: 10 }, (_, i) => ({ type: "text", text: "entry " + i })))
  assert.equal(Clipboard.parseHistory(many, 3).length, 3)
  assert.equal(Clipboard.parseHistory(many, 0).length, 10)
  const long = Clipboard.normalizeEntry({ type: "text", text: "x".repeat(9000) }, 0)
  assert.equal(long.text.length, 8192)
})

test("filters by every query word, case-insensitively, in text and image metadata", () => {
  const rows = Clipboard.parseHistory(JSON.stringify([
    { type: "text", text: "Hello Island world" },
    { type: "text", text: "hello there" },
    { type: "image", path: "/tmp/Screenshot 2026.png", mime: "image/png" },
    { type: "image", path: "/tmp/photo.jpg", mime: "image/jpeg" }
  ]), 0)
  assert.deepEqual(Clipboard.filterEntries(rows, "HELLO", 0).map(r => r.index), [0, 1])
  assert.deepEqual(Clipboard.filterEntries(rows, "hello world", 0).map(r => r.index), [0])
  assert.deepEqual(Clipboard.filterEntries(rows, "screenshot", 0).map(r => r.index), [2])
  assert.deepEqual(Clipboard.filterEntries(rows, "jpeg", 0).map(r => r.index), [3])
  assert.deepEqual(Clipboard.filterEntries(rows, "", 0).map(r => r.index), [0, 1, 2, 3])
  assert.deepEqual(Clipboard.filterEntries(rows, "hello", 1).map(r => r.index), [0])
  assert.deepEqual(Clipboard.filterEntries(rows, "absent", 0), [])
})

test("entry keys are stable by content and differ across entries", () => {
  const a = Clipboard.normalizeEntry({ type: "text", text: "same copy" }, 0)
  const b = Clipboard.normalizeEntry({ type: "text", text: "same copy" }, 7)
  assert.equal(Clipboard.entryKey(a), Clipboard.entryKey(b))
  assert.notEqual(Clipboard.entryKey(a), Clipboard.entryKey({ type: "text", text: "other copy" }))
  assert.equal(Clipboard.entryKey({ type: "image", path: "/x/y.png" }), "i:/x/y.png")
  assert.equal(Clipboard.entryKey(null), "")
})

test("previews collapse whitespace and name images by file", () => {
  assert.equal(Clipboard.previewText({ type: "text", text: "line one\n\n  line\ttwo " }), "line one line two")
  assert.equal(Clipboard.previewText({ type: "image", path: "/a/b/shot.png", mime: "image/png" }), "shot.png")
  assert.equal(Clipboard.kindLabel({ type: "image", mime: "image/jpeg" }), "image/jpeg")
  assert.equal(Clipboard.kindLabel({ type: "text" }), "Text")
  assert.equal(Clipboard.previewText(null), "")
})

test("stampSeen stamps first sight, keeps old stamps and prunes gone entries", () => {
  const a = { type: "text", text: "alpha" }
  const b = { type: "text", text: "beta" }
  const ka = Clipboard.entryKey(a)
  const kb = Clipboard.entryKey(b)
  const once = Clipboard.stampSeen({}, [a], 1000)
  assert.equal(once[ka], 1000)
  const twice = Clipboard.stampSeen(once, [a, b], 2000)
  assert.equal(twice[ka], 1000)
  assert.equal(twice[kb], 2000)
  const pruned = Clipboard.stampSeen(twice, [b], 3000)
  assert.deepEqual(Object.keys(pruned), [kb])
  assert.deepEqual(Clipboard.stampSeen(null, null, 1000), {})
})

test("purgeKeys only takes unpinned, visible entries older than the limit", () => {
  const day = 86400
  const now = 30 * day
  const mk = (text) => ({ type: "text", text })
  const old = mk("old one")
  const fresh = mk("fresh one")
  const pinned = mk("pinned old")
  const hidden = mk("hidden old")
  const unstamped = mk("never seen")
  const seen = {}
  seen[Clipboard.entryKey(old)] = now - 8 * day
  seen[Clipboard.entryKey(fresh)] = now - 1 * day
  seen[Clipboard.entryKey(pinned)] = now - 9 * day
  seen[Clipboard.entryKey(hidden)] = now - 9 * day
  const keys = Clipboard.purgeKeys([old, fresh, pinned, hidden, unstamped], seen,
    [Clipboard.entryKey(pinned)], [Clipboard.entryKey(hidden)], now, 7 * day)
  assert.deepEqual(keys, [Clipboard.entryKey(old)])
  // Exactly at the limit is not older than the limit.
  const edge = mk("edge")
  const edgeSeen = {}
  edgeSeen[Clipboard.entryKey(edge)] = now - 7 * day
  assert.deepEqual(Clipboard.purgeKeys([edge], edgeSeen, [], [], now, 7 * day), [])
})
