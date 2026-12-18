// Helpers for the Island's native clipboard history: parsing the clipboard
// plugin's history file, keeping each entry's index into that file (the
// copy helpers address entries by it), and filtering by a search query.
// Kept pure (no QML) so node can test them.

function textOf(value) {
  return String(value === undefined || value === null ? "" : value)
}

function basename(path) {
  var out = textOf(path)
  var ix = out.lastIndexOf("/")
  return ix >= 0 ? out.slice(ix + 1) : out
}

// One stored row shape, or null for anything unusable. The index is the
// entry's position in the file array, before any filtering, because the
// paste helpers address history entries by it.
function normalizeEntry(value, index) {
  if (!value || typeof value !== "object") return null
  var type = String(value.type || "")
  if (type === "text") {
    var body = textOf(value.text)
    if (body.trim() === "") return null
    return { index: index, type: "text", text: body.slice(0, 8192), mime: "text/plain", path: "" }
  }
  if (type === "image") {
    var path = textOf(value.path)
    if (path === "") return null
    return { index: index, type: "image", text: "", mime: textOf(value.mime) || "image/png", path: path }
  }
  return null
}

// clipboard-history.json as the plugin writes it: a JSON array, newest
// first. A limit of 0 or less means no cap.
function parseHistory(raw, limit) {
  var parsed = null
  try { parsed = JSON.parse(textOf(raw)) } catch (e) { return [] }
  if (!Array.isArray(parsed)) return []
  var max = Math.max(0, Math.floor(Number(limit) || 0))
  var out = []
  for (var i = 0; i < parsed.length; i++) {
    var entry = normalizeEntry(parsed[i], i)
    if (entry) out.push(entry)
    if (max > 0 && out.length >= max) break
  }
  return out
}

function haystack(entry) {
  if (!entry) return ""
  if (entry.type === "image") return ("image " + entry.mime + " " + basename(entry.path)).toLowerCase()
  return textOf(entry.text).toLowerCase()
}

// Every query word must appear, case-insensitively, in the entry text (or
// its mime/file name for images). Order is preserved; limit 0 = no cap.
function filterEntries(entries, query, limit) {
  var list = Array.isArray(entries) ? entries : []
  var q = textOf(query).toLowerCase().trim()
  var terms = q === "" ? [] : q.split(/\s+/)
  var max = Math.max(0, Math.floor(Number(limit) || 0))
  var out = []
  for (var i = 0; i < list.length; i++) {
    var entry = list[i]
    if (!entry) continue
    if (terms.length > 0) {
      var hay = haystack(entry)
      var ok = true
      for (var t = 0; t < terms.length; t++)
        if (hay.indexOf(terms[t]) < 0) { ok = false; break }
      if (!ok) continue
    }
    out.push(entry)
    if (max > 0 && out.length >= max) break
  }
  return out
}

// One-line preview for a row: whitespace collapsed, cut short.
function previewText(entry) {
  if (!entry) return ""
  if (entry.type === "image") return basename(entry.path) || entry.mime || "Image"
  return textOf(entry.text).replace(/\s+/g, " ").trim().slice(0, 160)
}

// The stable identity deletions and pins remember. It is derived from the
// content itself, not the file index, because the plugin rewrites its
// history file as new copies arrive and indexes shift under a saved one.
function entryKey(entry) {
  if (!entry) return ""
  if (entry.type === "image") return "i:" + String(entry.path || "")
  var body = String(entry.text || "")
  var hash = 5381
  for (var i = 0; i < body.length; i++)
    hash = ((hash << 5) + hash + body.charCodeAt(i)) >>> 0
  return "t:" + hash.toString(36) + ":" + body.length
}

function kindLabel(entry) {
  if (!entry) return ""
  return entry.type === "image" ? (entry.mime || "Image") : "Text"
}

// The history file carries no timestamps, so Island remembers when it
// first saw each entry (key -> epoch seconds) in its own state file.
// Entries are stamped on first sight; stamps for entries the plugin has
// since dropped are pruned.
function stampSeen(seen, entries, nowSec) {
  var out = {}
  var list = Array.isArray(entries) ? entries : []
  var now = Number(nowSec) || 0
  for (var i = 0; i < list.length; i++) {
    var key = entryKey(list[i])
    if (key === "") continue
    var prev = seen && isFinite(Number(seen[key])) ? Number(seen[key]) : 0
    out[key] = prev > 0 ? prev : now
  }
  return out
}

// Keys a bulk clear would hide: seen longer ago than maxAgeSec, not
// pinned, not already hidden. Unstamped entries are never eligible —
// their age is unknown, not zero.
function purgeKeys(entries, seen, pinnedKeys, hiddenKeys, nowSec, maxAgeSec) {
  var out = []
  var list = Array.isArray(entries) ? entries : []
  var now = Number(nowSec) || 0
  var maxAge = Number(maxAgeSec) || 0
  for (var i = 0; i < list.length; i++) {
    var key = entryKey(list[i])
    if (key === "") continue
    if (pinnedKeys && pinnedKeys.indexOf(key) >= 0) continue
    if (hiddenKeys && hiddenKeys.indexOf(key) >= 0) continue
    var t = seen && isFinite(Number(seen[key])) ? Number(seen[key]) : 0
    if (t > 0 && now - t > maxAge) out.push(key)
  }
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    normalizeEntry: normalizeEntry,
    parseHistory: parseHistory,
    filterEntries: filterEntries,
    previewText: previewText,
    kindLabel: kindLabel,
    entryKey: entryKey,
    stampSeen: stampSeen,
    purgeKeys: purgeKeys
  }
}
