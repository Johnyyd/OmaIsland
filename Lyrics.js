// Pure helpers for the lyrics page: turning MPRIS metadata into a usable
// query, choosing between LRCLIB candidates, parsing LRC timestamps, working
// out which line -- and which word -- the song is on, and bounding a fetched
// record before the island touches it.
//
// The LRC parsing, metadata cleaning and candidate scoring started from the
// crmne.lyrics plugin's Model.js (MIT, Copyright (c) 2026 Carmine Paolino),
// reshaped for a single-card island: plain functions, no state, and hard caps
// on everything that came off the network.

// Junk MPRIS metadata carries that a lyrics database does not. Bracket noise
// is matched anywhere inside the brackets; the dash form only strips a tail
// that is entirely noise ("Song - Live at Wembley" stays a live version of a
// real title rather than becoming "Song").
var BRACKETED_NOISE = /\s*[([][^)\]]*\b(remaster(ed)?|remix|live|acoustic|version|edit|mix|mono|stereo|deluxe|bonus|expanded|explicit|clean|radio|instrumental|karaoke|demo|take|session|anniversary|feat\.?|featuring|with|official|video|audio|visuali[sz]er|lyrics?|hd|hq|4k|8k|mv|m\/v|color coded|soundtrack|ost|reprise|slowed|reverb|sped up|nightcore|cover)\b[^)\]]*[)\]]/gi
var TRAILING_NOISE = /\s+[-–—]\s+(?:(?:19|20)\d{2}\s+)?(?:remaster(?:ed)?|radio edit|single version|album version|live|mono|stereo|re-?recorded|official (?:music )?video|official audio|lyric video|visuali[sz]er|color coded|audio|hd|hq|4k|8k|mv|m\/v)(?:\s+(?:version|edit|mix|remaster(?:ed)?|(?:19|20)\d{2}))?\s*$/i
var NOISE_WORD = /\b(remaster(ed)?|remix|live|acoustic|version|edit|mix|mono|stereo|deluxe|bonus|expanded|explicit|clean|radio|instrumental|karaoke|demo|take|session|anniversary|feat\.?|featuring|official|video|audio|visuali[sz]er|lyrics?|hd|hq|4k|8k|mv|m\/v|color coded|soundtrack|ost|reprise|slowed|reverb|sped up|nightcore|cover)\b/i
var TRAILING_BARE = /\s+(?:lyrics?|official (?:music )?video|official audio|lyric video|visuali[sz]er)\s*$/i
var FEATURING = /\s+[-(]?\s*\b(feat|ft|featuring)\b\.?\s+.*$/i
var PIPE_SPLIT = /\s*[|｜]\s*/
var TRACK_NUMBER = /^\s*(?:track\s*)?(?:#\s*)?\d{1,3}\s*[.)\-–—]\s+/i

// Invisible characters that carry no meaning: a zero-width space, the word
// joiner, the invisible maths operators browsers like to prefix onto a title,
// and a byte order mark. The zero-width joiner and non-joiner are left alone:
// they are load-bearing in emoji sequences and several scripts.
var DISPOSABLE = /[\u200b\u2060-\u2064\ufeff]/g

function trim(value) { return String(value === undefined || value === null ? "" : value).trim() }

function cleanTitle(title, artist) {
  var original = trim(title)
  var cleaned = original.replace(DISPOSABLE, "").trim()
  var name = cleanArtist(artist)
  if (name !== "") {
    var escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
    cleaned = cleaned.replace(new RegExp("^\\s*" + escaped + "\\s*[-–—:]\\s*", "i"), "")
  }
  cleaned = cleaned.replace(TRACK_NUMBER, "")
  cleaned = cleaned.replace(BRACKETED_NOISE, " ")
  cleaned = cleaned.replace(TRAILING_NOISE, "")
  cleaned = cleaned.replace(TRAILING_BARE, "")
  cleaned = cleaned.replace(FEATURING, "")
  // "Song | Official Video" is noise after the bar; keep the first real part.
  var parts = cleaned.split(PIPE_SPLIT)
  if (parts.length > 1) {
    for (var i = 0; i < parts.length; i++) {
      if (parts[i] !== "" && !NOISE_WORD.test(parts[i])) {
        cleaned = parts[i]
        break
      }
    }
  }
  cleaned = cleaned.replace(/\s+/g, " ").trim()
  return cleaned || original
}

// Players report collaborations in ways a database does not file them, and
// LRCLIB itself sometimes stores "TOOL;Tool" for a single artist. A comma is
// left alone because it is part of real names ("Tyler, The Creator").
function cleanArtist(artist) {
  var original = trim(artist)
  var cleaned = original.replace(DISPOSABLE, "").trim()
    .replace(FEATURING, "")
    .replace(/\s+[-–—]\s+topic\s*$/i, "")
    .replace(/^by\s+/i, "")
    .split(";")[0].trim()
  return cleaned || original
}

function fold(value) {
  var text = trim(value).toLowerCase()
  try { text = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "") } catch (e) { /* older engines */ }
  return text
}

// Punctuation that is never meaningful in a title match. Unicode letters and
// digits survive, so non-Latin scripts are not erased the way a plain
// [^a-z0-9] class would erase them.
var PUNCT = /[\s\-–—_.,!?;:'"“”‘’`´()[\]{}<>\/\\|*#@&+~=…·•«»¿¡、。，．・：；？！「」『』【】]/g

function normalize(value) {
  return fold(value)
    .replace(/['’`]/g, "")
    .replace(/&/g, " and ")
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
}

function compact(value) {
  return fold(value).replace(/&/g, "and").replace(PUNCT, "").trim()
}

function looseMatch(left, right) {
  var a = normalize(left)
  var b = normalize(right)
  if (a && b && (a === b || a.indexOf(b) !== -1 || b.indexOf(a) !== -1)) return true
  var ca = compact(left)
  var cb = compact(right)
  if (!ca || !cb) return false
  return ca === cb || ca.indexOf(cb) !== -1 || cb.indexOf(ca) !== -1
}

function tokens(value) {
  var text = normalize(value)
  return text === "" ? [] : text.split(" ")
}

// A 0..1 similarity that tolerates extra words (a live suffix, a featured
// artist, a translated subtitle) without accepting a different song.
function similarity(left, right) {
  var a = tokens(left)
  var b = tokens(right)
  var ca = compact(left)
  var cb = compact(right)
  if (!ca || !cb) return 0
  if (ca === cb) return 1
  var score = 0
  if (a.length && b.length) {
    var hits = 0
    for (var i = 0; i < a.length; i++) if (b.indexOf(a[i]) !== -1) hits++
    score = hits / Math.max(a.length, b.length)
  }
  var contain = ca.indexOf(cb) !== -1 || cb.indexOf(ca) !== -1
  if (contain) score = Math.max(score, Math.min(ca.length, cb.length) / Math.max(ca.length, cb.length))
  if (score === 0 && ca.length > 1 && cb.length > 1) {
    // Dice coefficient over character bigrams catches small typos.
    var grams = ({})
    var total = 0
    for (var i = 0; i < ca.length - 1; i++) { grams[ca.substr(i, 2)] = (grams[ca.substr(i, 2)] || 0) + 1; total++ }
    var common = 0
    for (var j = 0; j < cb.length - 1; j++) {
      var gram = cb.substr(j, 2)
      if (grams[gram]) { grams[gram]--; common++ }
    }
    if (total > 0) score = (2 * common) / (total + cb.length - 1)
  }
  return Math.max(0, Math.min(1, score))
}

// LRCLIB holds several uploads of the same title -- different masters, live
// takes, whole different songs -- so the track length is the strongest signal
// available. A couple of seconds' drift is normal; a minute means it is not
// the recording being played. A big drift is a penalty rather than a veto so
// an exact title/artist match still wins when the player reports no length.
function scoreCandidate(candidate, artist, title, duration, album) {
  if (!candidate) return -1
  var titleScore = similarity(candidate.trackName, title)
  if (titleScore < 0.55) return -1
  var score = Math.round(titleScore * 300)
  if (artist) {
    var artistScore = similarity(candidate.artistName, artist)
    if (artistScore >= 0.9 || looseMatch(candidate.artistName, artist)) score += 1000
    else score += Math.round(artistScore * 320)
  }
  if (album && looseMatch(candidate.albumName, album)) score += 40
  if (duration > 0 && candidate.duration > 0) {
    var drift = Math.abs(Number(candidate.duration) - Number(duration))
    if (drift <= 3) score += 300
    else if (drift <= 30) score += Math.round((30 - drift) * 10)
    else score -= Math.min(500, Math.round((drift - 30) * 5))
  }
  // Timestamps are the point of the page, so a synced upload wins a tie.
  if (candidate.syncedLyrics) score += 200
  else if (candidate.plainLyrics) score += 50
  return score
}

function pickCandidate(results, artist, title, duration, album) {
  var best = null
  var bestScore = -1
  var list = Array.isArray(results) ? results : []
  for (var i = 0; i < list.length && i < 50; i++) {
    var score = scoreCandidate(list[i], artist, title, duration, album)
    if (score > bestScore) {
      best = list[i]
      bestScore = score
    }
  }
  return bestScore < 0 ? null : best
}

// --- metadata variants ------------------------------------------------------

function uniqueStrings(values, limit) {
  var out = []
  for (var i = 0; i < values.length; i++) {
    var value = trim(values[i])
    if (value === "" || out.indexOf(value) !== -1) continue
    out.push(value)
    if (limit && out.length >= limit) break
  }
  return out
}

// "Artist - Title" is how YouTube and several MPRIS-adjacent players publish
// a track. Return the two sides so the caller can try either way round.
function splitTitleArtist(title) {
  var text = trim(title)
  var parts = text.split(/\s+[-–—]\s+/)
  if (parts.length < 2) return null
  var left = trim(parts[0])
  var right = trim(parts.slice(1).join(" - "))
  if (left === "" || right === "") return null
  return { left: left, right: right }
}

function titleVariants(title, artist) {
  var raw = trim(title)
  var name = cleanArtist(artist)
  var clean = cleanTitle(raw, name)
  var split = splitTitleArtist(raw)
  var values = [clean]
  // With no artist, "Artist - Song" is likely the title half on the right.
  if (split && name === "") values.push(cleanTitle(split.right, name))
  values.push(cleanTitle(raw))
  if (split) values.push(cleanTitle(split.left, name))
  values.push(raw)
  return uniqueStrings(values, 4)
}

function artistVariants(artist, title, albumArtist) {
  var primary = cleanArtist(artist)
  var values = [primary, cleanArtist(albumArtist)]
  // A title like "Artist - Song" can supply the artist when the player does
  // not publish one. Do not guess from the title when a real artist exists.
  if (primary === "" || primary.toLowerCase() === "unknown artist") {
    var split = splitTitleArtist(title)
    if (split) {
      values.push(cleanArtist(split.left))
      values.push(cleanArtist(split.right))
    }
  }
  values.push(trim(artist))
  return uniqueStrings(values, 4)
}

// Artist/title pairs worth sending to LRCLIB's exact endpoint, best first.
// Players that put both halves in the title are covered by trying either
// side as the artist rather than trusting one ordering.
function queryPairs(title, artist, albumArtist) {
  var raw = trim(title)
  var primary = cleanArtist(artist)
  var album = cleanArtist(albumArtist)
  var pairs = []
  function add(name, song) {
    var cleanName = trim(name)
    var cleanSong = trim(song)
    if (cleanName === "" || cleanSong === "") return
    for (var i = 0; i < pairs.length; i++)
      if (compact(pairs[i].artist) === compact(cleanName)
        && compact(pairs[i].title) === compact(cleanSong)) return
    pairs.push({ artist: cleanName, title: cleanSong })
  }
  add(primary, cleanTitle(raw, primary))
  if (album !== "" && compact(album) !== compact(primary)) add(album, cleanTitle(raw, primary))
  var split = splitTitleArtist(raw)
  if (split) {
    add(cleanArtist(split.left), cleanTitle(split.right))
    add(cleanArtist(split.right), cleanTitle(split.left))
  }
  return pairs.slice(0, 4)
}

// Stable, script-safe key for the in-memory cache.
function cacheKey(title, artist, album, duration) {
  var length = Number(duration)
  var bucket = length > 0 ? Math.round(length / 5) * 5 : 0
  return compact(title) + "|" + compact(artist) + "|" + compact(album) + "|" + bucket
}

// --- LRC ------------------------------------------------------------------

// `[mm:ss.cc]` with optional hundredths, and a line may carry several stamps
// when the same words repeat. Metadata tags such as [ar:] or [length:] do not
// match the digits and are skipped.
var TIMESTAMP_SOURCE = "\\[(\\d+):(\\d{1,2})(?:[.:](\\d+))?\\]"
var WORD_SOURCE = "<(\\d+):(\\d{1,2})(?:[.:](\\d+))?>"
var OFFSET_TAG = /\[offset:\s*([+-]?\d+)\s*\]/i

function stampSeconds(minutes, seconds, fraction) {
  var frac = fraction ? Number("0." + fraction) : 0
  return Number(minutes) * 60 + Number(seconds) + frac
}

// Enhanced LRC puts a `<mm:ss.xx>` before each word. Return the words with
// their own start times; the text is the same line without the tags.
function parseWordStamps(body, baseTime) {
  var words = []
  var re = new RegExp(WORD_SOURCE, "g")
  var marks = []
  var match
  while ((match = re.exec(body)) !== null) {
    marks.push({ time: stampSeconds(match[1], match[2], match[3]), start: match.index, end: re.lastIndex })
  }
  if (!marks.length) return words
  // Text before the first tag still belongs to the line, at the head time.
  var prefix = body.slice(0, marks[0].start)
  if (trim(prefix) !== "") words.push({ time: Number(baseTime) || 0, text: prefix })
  for (var i = 0; i < marks.length; i++) {
    var start = marks[i].end
    var end = i + 1 < marks.length ? marks[i + 1].start : body.length
    var text = body.slice(start, end)
    if (trim(text) === "") continue
    words.push({ time: marks[i].time, text: text })
  }
  return words
}

function parseSynced(text) {
  var source = String(text || "").replace(/^\ufeff/, "").replace(/\r\n?/g, "\n").split("\n")
  var offset = 0
  var offsetMatch = source.join("\n").match(OFFSET_TAG)
  if (offsetMatch) offset = (Number(offsetMatch[1]) || 0) / 1000
  var lines = []
  var timestamp = new RegExp(TIMESTAMP_SOURCE, "g")
  for (var i = 0; i < source.length; i++) {
    var raw = source[i]
    var times = []
    var cursor = 0
    var match
    timestamp.lastIndex = 0
    while ((match = timestamp.exec(raw)) !== null) {
      // Only stamps at the head of the line count; anything later is lyrics.
      if (match.index !== cursor) break
      cursor = timestamp.lastIndex
      times.push(stampSeconds(match[1], match[2], match[3]))
    }
    if (!times.length) continue
    var body = raw.slice(cursor)
    var words = parseWordStamps(body, times[0])
    var display = ""
    if (words.length) {
      for (var w = 0; w < words.length; w++) display += words[w].text
    } else {
      display = body.replace(new RegExp(WORD_SOURCE, "g"), "")
    }
    display = display.replace(/\s+/g, " ").trim().slice(0, 220)
    if (display === "") continue
    // A repeated line carries several head timestamps. The word stamps belong
    // to the first occurrence, so shift them to each repeat.
    for (var t = 0; t < times.length; t++) {
      var shift = t === 0 ? 0 : times[t] - times[0]
      var lineWords = []
      for (var k = 0; k < words.length; k++) {
        lineWords.push({ time: Math.max(0, words[k].time + shift), text: words[k].text })
      }
      lines.push({ time: Math.max(0, times[t]), text: display, words: lineWords })
    }
  }
  lines.sort(function (a, b) { return a.time - b.time })
  // A positive [offset:] means the words are sung sooner, so it is subtracted.
  if (offset !== 0) {
    for (var n = 0; n < lines.length; n++) {
      lines[n].time = Math.max(0, lines[n].time - offset)
      for (var m = 0; m < lines[n].words.length; m++)
        lines[n].words[m].time = Math.max(0, lines[n].words[m].time - offset)
    }
  }
  // Drop exact duplicates that some files carry.
  var unique = []
  var last = null
  for (var u = 0; u < lines.length; u++) {
    if (last && Math.abs(lines[u].time - last.time) < 0.001 && lines[u].text === last.text) continue
    unique.push(lines[u])
    last = lines[u]
  }
  return unique
}

function estimateLineSeconds(text) {
  var words = String(text || "").split(/\s+/).length || 1
  return Math.max(1.6, Math.min(10, words * 0.42 + 0.6))
}

// Fill in line ends and word timings. Ordinary LRC only has one timestamp per
// line; spreading the words across the line is what lets the card light them
// one at a time without inventing a second database.
function finalizeLines(lines, duration) {
  var out = []
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    var next = i + 1 < lines.length ? lines[i + 1].time : (duration > 0 ? duration : line.time + estimateLineSeconds(line.text))
    var end = Math.max(line.time + 0.35, next)
    var words = []
    if (line.words && line.words.length) {
      for (var w = 0; w < line.words.length; w++) {
        var word = line.words[w]
        var wordEnd = w + 1 < line.words.length ? line.words[w + 1].time
          : Math.min(end, word.time + Math.max(0.6, word.text.replace(/\s/g, "").length * 0.22))
        words.push({ time: word.time, end: Math.max(word.time + 0.08, wordEnd), text: word.text })
      }
    } else {
      var chunks = line.text.match(/\S+\s*/g) || [line.text]
      var singEnd = Math.min(end, line.time + Math.max(1.4, Math.min(12, chunks.length * 0.62)))
      var weights = []
      var total = 0
      for (var c = 0; c < chunks.length; c++) {
        var weight = Math.max(1, chunks[c].replace(/\s/g, "").length)
        weights.push(weight)
        total += weight
      }
      var at = line.time
      for (var d = 0; d < chunks.length; d++) {
        var span = total > 0 ? (singEnd - line.time) * (weights[d] / total) : 0
        var wordStart = at
        at += Math.max(0.08, span)
        words.push({ time: wordStart, end: Math.min(singEnd, Math.max(wordStart + 0.08, at)), text: chunks[d] })
      }
      if (words.length) words[words.length - 1].end = Math.max(words[words.length - 1].time + 0.08, singEnd)
    }
    out.push({ time: line.time, end: end, text: line.text, words: words })
  }
  return out
}

// Index of the line the song is on, or -1 before the first one starts. Binary
// search because this runs on a timer while the track plays.
function activeLine(lines, position) {
  var list = lines || []
  var at = Number(position) || 0
  var low = 0
  var high = list.length - 1
  var found = -1
  while (low <= high) {
    var mid = (low + high) >> 1
    if (list[mid].time <= at) {
      found = mid
      low = mid + 1
    } else {
      high = mid - 1
    }
  }
  return found
}

// Which word in a line is being sung, and how far through it the playhead is.
// The fraction keeps the highlight moving inside a long word instead of
// snapping once per word.
function wordProgress(line, position) {
  var words = line && line.words ? line.words : []
  var at = Number(position) || 0
  var low = 0
  var high = words.length - 1
  var index = -1
  while (low <= high) {
    var mid = (low + high) >> 1
    if (words[mid].time <= at) {
      index = mid
      low = mid + 1
    } else {
      high = mid - 1
    }
  }
  var fraction = 0
  if (index >= 0) {
    var word = words[index]
    var span = Math.max(0.12, Number(word.end || 0) - Number(word.time || 0))
    fraction = Math.max(0, Math.min(1, (at - word.time) / span))
  }
  return { index: index, fraction: fraction }
}

// --- shaping a network response --------------------------------------------

// Bounds a raw LRCLIB record into what the island shows: parsed synced lines
// when there are any, the plain text when there are not, and an "empty" mark
// when there is nothing at all. Everything is size-capped before parsing.
function build(record, key) {
  if (!record) return { lines: [], plain: "", instrumental: false, empty: true, for: key, duration: 0 }
  var synced = String(record.syncedLyrics || "")
  var plain = String(record.plainLyrics || "")
  if (synced.length > 100000) synced = synced.slice(0, 100000)
  if (plain.length > 20000) plain = plain.slice(0, 20000)
  var lines = synced ? parseSynced(synced) : []
  var duration = Number(record.duration) || 0
  if (lines.length) lines = finalizeLines(lines, duration)
  if (lines.length > 300) lines = lines.slice(0, 300)
  var instrumental = record.instrumental === true
  return {
    lines: lines,
    plain: lines.length ? "" : plain,
    instrumental: instrumental,
    empty: !lines.length && !plain && !instrumental,
    for: key,
    duration: duration
  }
}

// A raw record is only adopted when LRCLIB's documented fields are the types
// it claims to be; anything else is treated as no record.
function isRecord(value) {
  if (!value || typeof value !== "object") return false
  return (typeof value.syncedLyrics === "string" && value.syncedLyrics !== "")
    || (typeof value.plainLyrics === "string" && value.plainLyrics !== "")
    || value.instrumental === true
}

if (typeof module !== "undefined") {
  module.exports = {
    cleanTitle: cleanTitle,
    cleanArtist: cleanArtist,
    normalize: normalize,
    looseMatch: looseMatch,
    similarity: similarity,
    pickCandidate: pickCandidate,
    titleVariants: titleVariants,
    artistVariants: artistVariants,
    queryPairs: queryPairs,
    splitTitleArtist: splitTitleArtist,
    cacheKey: cacheKey,
    parseSynced: parseSynced,
    activeLine: activeLine,
    wordProgress: wordProgress,
    build: build,
    isRecord: isRecord
  }
}
