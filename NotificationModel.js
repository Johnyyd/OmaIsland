// Helpers for the Island's notification history: parsing the notification
// service's persisted history (history.json), merging it with the
// notifications seen this session, and finding the window a notification
// came from. Kept pure (no QML) so node can test them.

// The service keeps a row for 24 hours (Store.RETENTION_HOURS) and at most
// 100; the Island mirrors both limits.
var RETENTION_SECONDS = 24 * 3600
var HISTORY_LIMIT = 100
// The same notification arrives twice: once over D-Bus this session, once
// from history.json when its card closes. Their timestamps differ by up to
// the card's lifetime, so a match allows the rows to disagree by this much.
var DUPLICATE_WINDOW_SECONDS = 10

var BROWSER_CLASSES = /^(chrome|chromium|firefox|zen|brave|edge|vivaldi|helium)/
var BROWSER_SUFFIX =
  /\s*[-–—|]\s*(google chrome|chromium|mozilla firefox|firefox|zen browser|brave origin|brave|microsoft edge|vivaldi|helium)\s*$/
// Labels that name nobody: common subdomains and public suffixes.
var GENERIC_LABELS = { www: 1, app: 1, web: 1, my: 1, m: 1, mail: 1, com: 1,
                       org: 1, net: 1, io: 1, co: 1, dev: 1, ai: 1, so: 1,
                       site: 1, uk: 1 }

function text(value) {
  return String(value === undefined || value === null ? "" : value)
}

function cleanText(value, limit) {
  var out = text(value)
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "")
    .replace(/<[^>]+>/g, " ")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&#39;/g, "'")
    .replace(/&amp;/g, "&")
    .replace(/\\n/g, " ")
    .replace(/\s+/g, " ").trim()
  var max = Math.max(0, Number(limit) || 0)
  return max > 0 ? out.slice(0, max) : out
}

function numberOf(value) {
  var n = Number(value)
  return isFinite(n) ? n : 0
}

// One stored row shape, whatever its source. Returns null for a row with no
// summary and no body: there is nothing to show or open.
function normalizeEntry(raw) {
  if (!raw || typeof raw !== "object") return null
  var ts = numberOf(raw.ts || raw.timestamp)
  if (ts > 1e12) ts = ts / 1000
  var closedTs = numberOf(raw.closedTs || raw.closed_ts)
  if (closedTs > 1e12) closedTs = closedTs / 1000
  var execArgv = ""
  if (Array.isArray(raw.execArgv)) execArgv = JSON.stringify(raw.execArgv)
  else execArgv = text(raw.execArgv)
  var entry = {
    key: text(raw.key),
    app: cleanText(raw.app, 128),
    appIcon: text(raw.appIcon).trim().slice(0, 256),
    glyph: text(raw.glyph).trim().slice(0, 8),
    summary: cleanText(raw.summary, 512),
    body: cleanText(raw.body || raw.rawBody, 1024),
    source: cleanText(raw.source, 256),
    link: cleanText(raw.link, 512),
    execArgv: execArgv,
    senderPid: Math.floor(numberOf(raw.senderPid)),
    urgency: Math.max(0, Math.min(2, Math.floor(numberOf(raw.urgency === undefined ? 1 : raw.urgency)))),
    ts: ts || closedTs,
    closedTs: closedTs
  }
  return entry.summary !== "" || entry.body !== "" ? entry : null
}

// A saved history, either as one JSON array (the notification service's
// history.json) or one entry per line (the notification center's archive).
// Anything unusable parses to an empty list.
function parseHistory(value, nowSeconds, limit, retentionSeconds) {
  var rawText = text(value)
  var rows = []
  try { rows = JSON.parse(rawText) } catch (e) { rows = null }
  if (!Array.isArray(rows)) {
    rows = []
    var lines = rawText.split("\n")
    for (var k = 0; k < lines.length; k++) {
      if (lines[k].trim() === "") continue
      try { rows.push(JSON.parse(lines[k])) } catch (e2) { /* skip the line */ }
    }
  }
  if (!Array.isArray(rows)) return []
  var now = numberOf(nowSeconds) || Date.now() / 1000
  var retention = numberOf(retentionSeconds) || RETENTION_SECONDS
  var cutoff = now - retention
  var out = []
  for (var i = 0; i < rows.length; i++) {
    var entry = normalizeEntry(rows[i])
    if (!entry) continue
    if ((entry.closedTs || entry.ts) <= cutoff) continue
    out.push(entry)
  }
  out.sort(function(a, b) { return b.ts - a.ts })
  return out.slice(0, Math.max(0, Number(limit) || HISTORY_LIMIT))
}

function sameNotification(a, b) {
  if (!a || !b) return false
  if (Math.abs(numberOf(a.ts) - numberOf(b.ts)) > DUPLICATE_WINDOW_SECONDS) return false
  return a.app.toLowerCase() === b.app.toLowerCase()
    && a.summary.toLowerCase() === b.summary.toLowerCase()
    && a.body.toLowerCase() === b.body.toLowerCase()
}

// Newest first, one row per notification. Where the session copy and the
// stored copy describe the same notification, the stored one's command,
// sender pid and link fill the gaps the D-Bus copy never carried.
// The merge itself, for rows already normalised (the shell keeps them
// normalised, so re-normalising on every invalidation is wasted work).
// Duplicates are bucketed by app+summary+body, so the candidate check
// only scans rows that could actually match.
function mergeNormalized(session, stored, limit) {
  var combined = []
  var lists = [stored, session]
  for (var l = 0; l < lists.length; l++) {
    var list = Array.isArray(lists[l]) ? lists[l] : []
    for (var i = 0; i < list.length; i++)
      if (list[i]) combined.push(Object.assign({}, list[i]))
  }
  combined.sort(function(a, b) { return b.ts - a.ts })
  var out = []
  var buckets = {}
  for (var j = 0; j < combined.length; j++) {
    var candidate = combined[j]
    var key = String(candidate.app || "").toLowerCase() + "|"
      + String(candidate.summary || "").toLowerCase() + "|"
      + String(candidate.body || "").toLowerCase()
    var bucket = buckets[key] || []
    var found = null
    for (var k = 0; k < bucket.length; k++)
      if (Math.abs(numberOf(bucket[k].ts) - numberOf(candidate.ts)) <= DUPLICATE_WINDOW_SECONDS) {
        found = bucket[k]
        break
      }
    if (!found) {
      out.push(candidate)
      bucket.push(candidate)
      buckets[key] = bucket
      continue
    }
    if (!found.execArgv && candidate.execArgv) found.execArgv = candidate.execArgv
    if (!found.senderPid && candidate.senderPid) found.senderPid = candidate.senderPid
    if (!found.link && candidate.link) found.link = candidate.link
    if (!found.appIcon && candidate.appIcon) found.appIcon = candidate.appIcon
    if (!found.glyph && candidate.glyph) found.glyph = candidate.glyph
    if (!found.source && candidate.source) found.source = candidate.source
    if (candidate.ts > found.ts) found.ts = candidate.ts
    if (candidate.closedTs > found.closedTs) found.closedTs = candidate.closedTs
  }
  return out.slice(0, Math.max(0, Number(limit) || HISTORY_LIMIT))
}

function mergeEntries(session, stored, limit) {
  function normalized(list) {
    var out = []
    var src = Array.isArray(list) ? list : []
    for (var i = 0; i < src.length; i++) {
      var entry = normalizeEntry(src[i])
      if (entry) out.push(entry)
    }
    return out
  }
  return mergeNormalized(normalized(session), normalized(stored), limit)
}

// The command an --exec notification runs, only ever a plain argv of strings.
function parseExecArgv(value) {
  var argv = value
  if (typeof value === "string") {
    if (value.trim() === "") return null
    try { argv = JSON.parse(value) } catch (e) { return null }
  }
  if (!Array.isArray(argv) || argv.length === 0) return null
  for (var i = 0; i < argv.length; i++)
    if (typeof argv[i] !== "string" || argv[i] === "") return null
  return argv
}

// The host a source names, when it names one: "app.slack.com" stays,
// "Slack" and "example" do not.
function hostnameOf(source) {
  var host = text(source).trim().toLowerCase()
    .replace(/^[a-z][a-z0-9+.-]*:\/\//, "").split(/[\/?#]/)[0]
    .replace(/:\d+$/, "")
  var labels = host.split(".")
  if (labels.length < 2) return ""
  for (var i = 0; i < labels.length; i++)
    if (!/^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/.test(labels[i])) return ""
  return /^[a-z]{2,}$/.test(labels[labels.length - 1]) ? host : ""
}

function slugOf(value) {
  return text(value).toLowerCase().replace(/[^a-z0-9]+/g, "")
}

// Whole words only: "slack" must not match "slackline".
function wordIn(haystack, word) {
  var at = haystack.indexOf(word)
  while (at >= 0) {
    var before = at === 0 ? "" : haystack.charAt(at - 1)
    var after = text(haystack).charAt(at + word.length)
    if (!/[a-z0-9]/.test(before) && !/[a-z0-9]/.test(after)) return true
    at = haystack.indexOf(word, at + 1)
  }
  return false
}

// What to look for in a browser title, most telling first.
function brandsOf(host) {
  var labels = String(host || "").toLowerCase().split(".")
  var out = []
  for (var i = 0; i < labels.length; i++) {
    if (labels[i].length >= 4 && !GENERIC_LABELS[labels[i]]) { out.push(labels[i]); break }
  }
  var registered = labels.length >= 2 ? labels[labels.length - 2] : ""
  if (registered.length >= 4 && !GENERIC_LABELS[registered] && out.indexOf(registered) < 0)
    out.push(registered)
  return out
}

function focusOrderOf(win) {
  var n = Number(win && win.focusOrder)
  return isNaN(n) ? 9999 : n
}

// Of several windows that all match, the one focused most recently.
function mostRecent(candidates) {
  if (!candidates.length) return null
  var best = candidates[0]
  for (var i = 1; i < candidates.length; i++)
    if (focusOrderOf(candidates[i]) < focusOrderOf(best)) best = candidates[i]
  return best
}

function slugMatches(win, slug) {
  if (!slug || slug.length < 4) return false
  return slugOf(win.appId) === slug || slugOf(win.label) === slug || slugOf(win.key) === slug
}

// The window a notification belongs to, most certain first: the sender
// process's own window, then a window showing its source (a web app's host
// in its class, or a browser tab's brand in its title), then its app name.
function findWindow(entry, windows) {
  var list = Array.isArray(windows) ? windows : []
  var usable = []
  for (var i = 0; i < list.length; i++)
    if (list[i] && text(list[i].address).trim() !== "") usable.push(list[i])
  if (!entry || usable.length === 0) return null

  var pid = Math.floor(numberOf(entry.senderPid))
  if (pid > 0) {
    var byPid = usable.filter(function(w) { return Math.floor(numberOf(w.pid)) === pid })
    var win = mostRecent(byPid)
    if (win) return win
  }

  var source = text(entry.source).trim()
  var host = hostnameOf(source)
  if (host) {
    var hostSlug = slugOf(host)
    var byClass = usable.filter(function(w) {
      var cls = text(w.appId).toLowerCase()
      return cls.indexOf(host) >= 0
        || cls.indexOf(host.replace(/\./g, "__")) >= 0
        || (hostSlug.length >= 4 && slugOf(cls).indexOf(hostSlug) >= 0)
    })
    var found = mostRecent(byClass)
    if (found) return found

    var brands = brandsOf(host)
    for (var b = 0; b < brands.length; b++) {
      var byTitle = usable.filter(function(w) {
        if (!BROWSER_CLASSES.test(text(w.appId).toLowerCase())) return false
        var title = text(w.title).toLowerCase().replace(BROWSER_SUFFIX, "")
        return wordIn(title, brands[b])
      })
      found = mostRecent(byTitle)
      if (found) return found
    }
    return null
  }

  if (source) {
    var lower = source.toLowerCase()
    var words = lower.split(/[^a-z0-9]+/).filter(function(w) { return w })
    var tail = words.length > 1 ? "." + words.join(".") : ""
    var bySource = usable.filter(function(w) {
      var cls = text(w.appId).toLowerCase()
      if (cls === lower) return true
      var dotted = "." + cls.replace(/[^a-z0-9]+/g, ".")
      if (tail && dotted.slice(-tail.length) === tail) return true
      if (slugMatches(w, slugOf(source))) return true
      if (cls.indexOf("chrome-") !== 0) return false
      var labels = cls.substring(7).split("__")[0].split(".")
      return labels.indexOf(slugOf(source)) >= 0
    })
    var sourceWin = mostRecent(bySource)
    if (sourceWin) return sourceWin
  }

  var appSlug = slugOf(entry.app)
  var byApp = usable.filter(function(w) { return slugMatches(w, appSlug) })
  return mostRecent(byApp)
}

// The stable identity a deletion remembers, so a row can be hidden in the
// Island's own state file without touching the services' archives. Rows
// carry a key; fall back to when + app + summary when one does not.
function entryId(entry) {
  if (!entry) return ""
  if (String(entry.key || "") !== "") return String(entry.key)
  return [numberOf(entry.ts), text(entry.app), text(entry.summary)].join("|")
}

function relativeTime(ts, nowSeconds) {
  var diff = numberOf(nowSeconds) - numberOf(ts)
  if (!(diff >= 60)) return "now"
  if (diff < 3600) return Math.floor(diff / 60) + "m"
  if (diff < 86400) return Math.floor(diff / 3600) + "h"
  return Math.floor(diff / 86400) + "d"
}

if (typeof module !== "undefined") {
  module.exports = {
    cleanText: cleanText,
    normalizeEntry: normalizeEntry,
    parseHistory: parseHistory,
    mergeEntries: mergeEntries,
    mergeNormalized: mergeNormalized,
    parseExecArgv: parseExecArgv,
    hostnameOf: hostnameOf,
    findWindow: findWindow,
    entryId: entryId,
    relativeTime: relativeTime
  }
}
