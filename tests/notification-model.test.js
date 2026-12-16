const test = require("node:test")
const assert = require("node:assert/strict")
const Notifications = require("../NotificationModel.js")

const NOW = 1797225600

function stored(extra) {
  return Object.assign({
    key: "k1", originalId: 1, senderPid: 0, execArgv: "", glyph: "",
    app: "Orca", appIcon: "orca-ide", summary: "Build finished",
    body: "All tests pass", rawBody: "", source: "Orca",
    urgency: 1, expireTimeout: 0, duration: 8000,
    ts: NOW - 600, closed_ts: NOW - 300
  }, extra || {})
}

test("parses history newest first, drops rows past the 24 hour retention", () => {
  const text = JSON.stringify([
    stored({ key: "old", summary: "Yesterday", ts: NOW - 90000, closed_ts: NOW - 90000 }),
    stored({ key: "newer", summary: "Second", ts: NOW - 60, closed_ts: NOW - 30 }),
    stored({ key: "older", summary: "First", ts: NOW - 600, closed_ts: NOW - 300 })
  ])
  const rows = Notifications.parseHistory(text, NOW, 10)
  assert.deepEqual(rows.map(r => r.summary), ["Second", "First"])
  assert.equal(rows[0].closedTs, NOW - 30)
})

test("unusable history reads as an empty list, and markup is stripped", () => {
  assert.deepEqual(Notifications.parseHistory("", NOW), [])
  assert.deepEqual(Notifications.parseHistory("not json", NOW), [])
  assert.deepEqual(Notifications.parseHistory("{}", NOW), [])
  assert.deepEqual(Notifications.parseHistory('[{"app":"X"}]', NOW), [])
  const rows = Notifications.parseHistory(JSON.stringify([
    stored({ summary: "<b>Bold</b> &amp; bright", body: "line one\nline two" })
  ]), NOW)
  assert.equal(rows[0].summary, "Bold & bright")
  assert.equal(rows[0].body, "line one line two")
})

test("reads the notification center's JSONL archive with millisecond timestamps", () => {
  const line = entry => JSON.stringify(entry)
  const text = [
    line({ key: "a", app: "Orca", appIcon: "orca-ide", summary: "Newer", body: "b", glyph: "", urgency: 2, timestamp: (NOW - 3600) * 1000 }),
    "not json at all",
    line({ key: "b", app: "Ghostty", summary: "Older", body: "", timestamp: (NOW - 90000) * 1000 })
  ].join("\n")
  // The archive keeps 30 days, well past the service's one day.
  const rows = Notifications.parseHistory(text, NOW, 10, 30 * 86400)
  assert.deepEqual(rows.map(r => r.summary), ["Newer", "Older"])
  assert.equal(rows[0].ts, NOW - 3600)
  assert.equal(rows[0].urgency, 2)
  assert.equal(Notifications.parseHistory(text, NOW, 10).length, 1)
})

test("merges the session copy into the stored one within the duplicate window", () => {
  const session = [{
    app: "Orca", appIcon: "", summary: "Build finished", body: "All tests pass",
    source: "", execArgv: "", senderPid: 0, urgency: 1, ts: NOW - 605
  }]
  const storedRows = [stored({ execArgv: '["omarchy-open","orca"]', senderPid: 5192 })]
  const merged = Notifications.mergeEntries(session, storedRows, 10)
  assert.equal(merged.length, 1)
  assert.equal(merged[0].execArgv, '["omarchy-open","orca"]')
  assert.equal(merged[0].senderPid, 5192)
  assert.equal(merged[0].appIcon, "orca-ide")
  // The same words minutes later are a second message, not a copy.
  const later = [Object.assign({}, session[0], { ts: NOW - 60 })]
  assert.equal(Notifications.mergeEntries(later, storedRows, 10).length, 2)
})

test("only a plain argv of strings parses as an executable command", () => {
  assert.deepEqual(Notifications.parseExecArgv('["xdg-open","https://example.com"]'),
    ["xdg-open", "https://example.com"])
  assert.deepEqual(Notifications.parseExecArgv(["notify-send", "hi"]), ["notify-send", "hi"])
  assert.equal(Notifications.parseExecArgv(""), null)
  assert.equal(Notifications.parseExecArgv("rm -rf /"), null)
  assert.equal(Notifications.parseExecArgv('["ok", 3]'), null)
  assert.equal(Notifications.parseExecArgv('{"a":1}'), null)
})

test("a source names a host only when it really is one", () => {
  assert.equal(Notifications.hostnameOf("app.slack.com"), "app.slack.com")
  assert.equal(Notifications.hostnameOf("https://Example.com:8443/path?q=1"), "example.com")
  assert.equal(Notifications.hostnameOf("Slack"), "")
  assert.equal(Notifications.hostnameOf("file.txt"), "file.txt")
  assert.equal(Notifications.hostnameOf("two words"), "")
})

function win(extra) {
  return Object.assign({
    address: "0x1", minimized: false, appId: "chromium", label: "Chromium",
    title: "Inbox - Google Chrome", pid: 0, focusOrder: 5
  }, extra || {})
}

test("finds a notification's window by sender pid first", () => {
  const windows = [
    win({ address: "0xaaa", appId: "orca-ide", label: "Orca", title: "Orca", pid: 42, focusOrder: 3 }),
    win({ address: "0xbbb", appId: "orca-ide", label: "Orca", title: "Orca", pid: 42, focusOrder: 1 })
  ]
  const entry = { app: "Something Else", source: "", senderPid: 42 }
  assert.equal(Notifications.findWindow(entry, windows).address, "0xbbb")
})

test("finds a web app window by its host, and a browser tab by its brand", () => {
  const slack = win({ address: "0x5", appId: "chrome-app.slack.com__default", label: "Slack", title: "Slack" })
  assert.equal(Notifications.findWindow({ app: "x", source: "app.slack.com", senderPid: 0 }, [slack]).address, "0x5")

  const mail = win({ address: "0x9", title: "Google Calendar - Google Chrome" })
  assert.equal(Notifications.findWindow({ app: "x", source: "mail.google.com", senderPid: 0 }, [mail]).address, "0x9")
  // A generic subdomain alone must not claim every browser window.
  assert.equal(Notifications.findWindow({ app: "x", source: "mail.example.com", senderPid: 0 }, [mail]), null)
})

test("finds a native app window by name slug and prefers the recent one", () => {
  const windows = [
    win({ address: "0x1", appId: "com.mitchellh.ghostty", label: "Ghostty", title: "~", focusOrder: 4 }),
    win({ address: "0x2", appId: "com.mitchellh.ghostty", label: "Ghostty", title: "~/code", focusOrder: 0 })
  ]
  assert.equal(Notifications.findWindow({ app: "Ghostty", source: "Ghostty", senderPid: 0 }, windows).address, "0x2")
  assert.equal(Notifications.findWindow({ app: "Nope", source: "Nope", senderPid: 0 }, windows), null)
  assert.equal(Notifications.findWindow({ app: "Ghostty", source: "Ghostty", senderPid: 0 },
    [win({ address: "", appId: "com.mitchellh.ghostty" })]), null)
})

test("mergeNormalized merges pre-normalised rows the same way", () => {
  const session = [{ key: "", app: "Orca", appIcon: "", summary: "Build finished", body: "All tests pass", source: "", link: "", execArgv: "", senderPid: 0, urgency: 1, ts: NOW - 605, closedTs: 0 }]
  const storedRows = [Notifications.normalizeEntry(stored({ execArgv: '["omarchy-open","orca"]', senderPid: 5192 }))]
  const merged = Notifications.mergeNormalized(session, storedRows, 10)
  assert.equal(merged.length, 1)
  assert.equal(merged[0].execArgv, '["omarchy-open","orca"]')
  assert.equal(merged[0].senderPid, 5192)
  // Inputs are not mutated by the fill-in merge.
  assert.equal(session[0].execArgv, "")
})

test("entry identity prefers the stored key and falls back to a composite", () => {
  assert.equal(Notifications.entryId({ key: "nmx1", ts: 5, app: "Orca", summary: "Done" }), "nmx1")
  assert.equal(Notifications.entryId({ key: "", ts: 5, app: "Orca", summary: "Done" }), "5|Orca|Done")
  assert.equal(Notifications.entryId({ ts: 7, app: "A", summary: "B" }), "7|A|B")
  assert.equal(Notifications.entryId(null), "")
})

test("relative time reads now, minutes, hours and days", () => {
  assert.equal(Notifications.relativeTime(NOW - 30, NOW), "now")
  assert.equal(Notifications.relativeTime(NOW - 5 * 60, NOW), "5m")
  assert.equal(Notifications.relativeTime(NOW - 3 * 3600, NOW), "3h")
  assert.equal(Notifications.relativeTime(NOW - 2 * 86400, NOW), "2d")
})
