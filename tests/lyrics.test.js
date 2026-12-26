const test = require("node:test")
const assert = require("node:assert/strict")
const Lyrics = require("../Lyrics.js")

test("cleanTitle strips noise tags, trailing remaster notes and features", () => {
  assert.equal(Lyrics.cleanTitle("Song (Remastered 2011) feat. Y"), "Song")
  assert.equal(Lyrics.cleanTitle("Song - 2011 Remaster"), "Song")
  assert.equal(Lyrics.cleanTitle("Song [Live] (feat. Z)"), "Song")
  assert.equal(Lyrics.cleanTitle("Song (with Bonus Track)"), "Song")
  assert.equal(Lyrics.cleanTitle("Cafe\u200b Song"), "Cafe Song")
})

test("cleanTitle keeps the original when cleaning would leave nothing", () => {
  assert.equal(Lyrics.cleanTitle("(Remastered)"), "(Remastered)")
  assert.equal(Lyrics.cleanTitle(""), "")
  assert.equal(Lyrics.cleanTitle(null), "")
})

test("cleanArtist keeps the first listed artist and drops featuring credits", () => {
  assert.equal(Lyrics.cleanArtist("Artist feat. Guest; Other"), "Artist")
  assert.equal(Lyrics.cleanArtist("TOOL;Tool"), "TOOL")
  assert.equal(Lyrics.cleanArtist("A & B"), "A & B")
  assert.equal(Lyrics.cleanArtist(""), "")
})

test("looseMatch ignores case, accents, ampersands and punctuation", () => {
  assert.equal(Lyrics.looseMatch("Café", "cafe"), true)
  assert.equal(Lyrics.looseMatch("Rock & Roll", "rock and roll"), true)
  assert.equal(Lyrics.looseMatch("Song Title", "Song"), true)
  assert.equal(Lyrics.looseMatch("Song", "Song Title"), true)
  assert.equal(Lyrics.looseMatch("Song", "Other"), false)
  assert.equal(Lyrics.looseMatch("", "anything"), false)
  assert.equal(Lyrics.looseMatch("", ""), false)
})

test("parseSynced turns stamps into sorted times and skips metadata tags", () => {
  const lines = Lyrics.parseSynced(
    "[00:12.34]Hello\r\n[00:05.00][00:20.50]Again\n[ar:Someone]\n[01:02:500]End\nplain [00:03.00] inline\n[00:01.5]one"
  )
  assert.deepEqual(lines, [
    { time: 1.5, text: "one" },
    { time: 5, text: "Again" },
    { time: 12.34, text: "Hello" },
    { time: 20.5, text: "Again" },
    { time: 62.5, text: "End" }
  ])
})

test("parseSynced caps line text at 200 characters", () => {
  const lines = Lyrics.parseSynced("[00:01]  " + "x".repeat(250))
  assert.equal(lines.length, 1)
  assert.equal(lines[0].text.length, 200)
})

test("parseSynced accepts colons in the fraction and an empty input", () => {
  assert.deepEqual(Lyrics.parseSynced("[00:01:50]hi"), [{ time: 1.5, text: "hi" }])
  assert.deepEqual(Lyrics.parseSynced(""), [])
  assert.deepEqual(Lyrics.parseSynced(null), [])
})

test("activeLine finds the line at or before the position, -1 before the first", () => {
  const lines = [{ time: 1 }, { time: 2 }, { time: 3 }]
  assert.equal(Lyrics.activeLine(lines, 0), -1)
  assert.equal(Lyrics.activeLine(lines, 1), 0)
  assert.equal(Lyrics.activeLine(lines, 2), 1)
  assert.equal(Lyrics.activeLine(lines, 9), 2)
  assert.equal(Lyrics.activeLine([], 2), -1)
  assert.equal(Lyrics.activeLine([], 0), -1)
  assert.equal(Lyrics.activeLine([{ time: "1.5" }], "1.5"), 0)
  assert.equal(Lyrics.activeLine([{ time: 1 }], -5), -1)
})

test("pickCandidate prefers the matching artist, then a synced upload", () => {
  const base = { trackName: "Song", artistName: "Artist", duration: 200 }
  const picked = Lyrics.pickCandidate([
    { ...base, artistName: "Other", plainLyrics: "plain" },
    { ...base, plainLyrics: "plain" }
  ], "Artist", "Song", 200)
  assert.equal(picked.syncedLyrics, undefined)
  assert.equal(picked.plainLyrics, "plain")

  const synced = { ...base, syncedLyrics: "[00:01]x" }
  assert.equal(Lyrics.pickCandidate([{ ...base, plainLyrics: "p" }, synced], "Artist", "Song", 200), synced)
})

test("pickCandidate rejects wrong titles and durations more than 30s off", () => {
  assert.equal(Lyrics.pickCandidate([
    { trackName: "Other", artistName: "Artist", duration: 200, syncedLyrics: "x" }
  ], "Artist", "Song", 200), null)
  assert.equal(Lyrics.pickCandidate([
    { trackName: "Song", artistName: "Artist", duration: 231, syncedLyrics: "x" }
  ], "Artist", "Song", 200), null)
  assert.equal(Lyrics.pickCandidate([], "Artist", "Song", 200), null)
  assert.equal(Lyrics.pickCandidate(null, "Artist", "Song", 200), null)
})

test("pickCandidate tolerates junk durations and ignores results past the first 20", () => {
  const ok = { trackName: "Song", artistName: "Artist", duration: 200, syncedLyrics: "x" }
  // A play-loop length outside LRCLIB's 1..3600 window is treated as unknown
  // rather than rejecting every upload, and a missing length skips the check.
  const junkTrack = Lyrics.pickCandidate([ok], "Artist", "Song", 5000)
  assert.equal(junkTrack, ok)
  assert.equal(Lyrics.pickCandidate([ok], "Artist", "Song", 0), ok)
  const many = Array.from({ length: 21 }, (_, i) => i === 20
    ? ok
    : { trackName: "Noise", artistName: "Artist", duration: 200, syncedLyrics: "x" })
  assert.equal(Lyrics.pickCandidate(many, "Artist", "Song", 200), null)
})

test("build prefers synced lines, falls back to plain text and flags empty records", () => {
  assert.deepEqual(Lyrics.build({ syncedLyrics: "[00:01.00]hi", plainLyrics: "hi" }, "k:1"), {
    lines: [{ time: 1, text: "hi" }], plain: "", instrumental: false, empty: false, for: "k:1"
  })
  assert.deepEqual(Lyrics.build({ plainLyrics: "a\nb" }, "k"), {
    lines: [], plain: "a\nb", instrumental: false, empty: false, for: "k"
  })
  assert.deepEqual(Lyrics.build({ instrumental: true }, "k"), {
    lines: [], plain: "", instrumental: true, empty: false, for: "k"
  })
  assert.deepEqual(Lyrics.build(null, "k"), {
    lines: [], plain: "", instrumental: false, empty: true, for: "k"
  })
})

test("build treats a standalone music note as no lyrics", () => {
  const empty = { lines: [], plain: "", instrumental: false, empty: true, for: "k" }
  assert.deepEqual(Lyrics.build({ syncedLyrics: "♪" }, "k"), empty)
  assert.deepEqual(Lyrics.build({ syncedLyrics: "[00:01.00] ♪" }, "k"), empty)
  assert.deepEqual(Lyrics.build({ plainLyrics: "♪" }, "k"), empty)
})

test("build caps stored lyrics and parsed lines", () => {
  assert.equal(Lyrics.build({ plainLyrics: "x".repeat(25000) }, "k").plain.length, 20000)
  const many = Array.from({ length: 400 }, (_, i) => `[00:${String(i % 60).padStart(2, "0")}.00]line ${i}`).join("\n")
  const built = Lyrics.build({ syncedLyrics: many }, "k")
  assert.equal(built.lines.length, 300)
  assert.equal(built.plain, "")
})

test("clampOffset snaps to 0.1s steps, caps at plus/minus 2s and rejects junk", () => {
  assert.equal(Lyrics.clampOffset(0), 0)
  assert.equal(Lyrics.clampOffset(0.14), 0.1)
  assert.equal(Lyrics.clampOffset(0.15), 0.2)
  assert.equal(Lyrics.clampOffset(-0.25), -0.2)
  assert.equal(Lyrics.clampOffset(5), 2)
  assert.equal(Lyrics.clampOffset(-5), -2)
  assert.equal(Lyrics.clampOffset("0.3"), 0.3)
  assert.equal(Lyrics.clampOffset("junk"), 0)
  assert.equal(Lyrics.clampOffset(null), 0)
  assert.equal(Lyrics.clampOffset(undefined), 0)
})

test("formatOffset signs positive values and keeps one decimal", () => {
  assert.equal(Lyrics.formatOffset(0), "0.0s")
  assert.equal(Lyrics.formatOffset(0.3), "+0.3s")
  assert.equal(Lyrics.formatOffset(-1), "-1.0s")
  assert.equal(Lyrics.formatOffset(9), "+2.0s")
})

test("isRecord accepts only records with usable lyrics fields", () => {
  assert.equal(Lyrics.isRecord({ syncedLyrics: "x" }), true)
  assert.equal(Lyrics.isRecord({ plainLyrics: "x" }), true)
  assert.equal(Lyrics.isRecord({ instrumental: true }), true)
  assert.equal(Lyrics.isRecord({ syncedLyrics: "" }), false)
  assert.equal(Lyrics.isRecord({ plainLyrics: "" }), false)
  assert.equal(Lyrics.isRecord({ syncedLyrics: 5 }), false)
  assert.equal(Lyrics.isRecord({ instrumental: "yes" }), false)
  assert.equal(Lyrics.isRecord(null), false)
  assert.equal(Lyrics.isRecord("text"), false)
})
