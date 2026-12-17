const test = require("node:test")
const assert = require("node:assert/strict")
const Lyrics = require("../Lyrics.js")

test("cleans the noise players put around a title", () => {
  assert.equal(Lyrics.cleanTitle("Artist - Song (Official Video) | Lyrics", "Artist"), "Song")
  assert.equal(Lyrics.cleanTitle("Song - Remastered 2011"), "Song")
  assert.equal(Lyrics.cleanTitle("Song - 2011 Remaster"), "Song")
  assert.equal(Lyrics.cleanTitle("01. Song"), "Song")
  assert.equal(Lyrics.cleanTitle("Song (feat. Someone)"), "Song")
  assert.equal(Lyrics.cleanTitle("Song - Official Audio"), "Song")
})

test("keeps text that only looks like noise", () => {
  assert.equal(Lyrics.cleanTitle("Song - Live at Wembley"), "Song - Live at Wembley")
  assert.equal(Lyrics.cleanTitle("With or Without You"), "With or Without You")
  assert.equal(Lyrics.cleanTitle("Song - Part 2"), "Song - Part 2")
})

test("cleans collaboration and Topic artist names", () => {
  assert.equal(Lyrics.cleanArtist("Artist feat. Other"), "Artist")
  assert.equal(Lyrics.cleanArtist("TOOL;Tool"), "TOOL")
  assert.equal(Lyrics.cleanArtist("Artist - Topic"), "Artist")
})

test("matches titles across accents, punctuation and non-Latin scripts", () => {
  assert.ok(Lyrics.looseMatch("Beyoncé - Déjà Vu", "Deja Vu"))
  assert.ok(Lyrics.looseMatch("こんにちは", "こんにちは"))
  assert.ok(!Lyrics.looseMatch("Hello", "Goodbye"))
  assert.ok(Lyrics.similarity("One More Time", "One More Time (Remastered)") > 0.55)
})

test("builds artist/title pairs for either metadata ordering", () => {
  assert.deepEqual(Lyrics.queryPairs("Artist - Song", "", ""), [
    { artist: "Artist", title: "Song" },
    { artist: "Song", title: "Artist" }
  ])
  assert.deepEqual(Lyrics.queryPairs("Song - Artist", "Artist", "").slice(-1), [
    { artist: "Artist", title: "Song" }
  ])
  assert.deepEqual(Lyrics.queryPairs("Song (Official Video)", "Artist", "Album Artist"), [
    { artist: "Artist", title: "Song" },
    { artist: "Album Artist", title: "Song" }
  ])
})

test("parses plain LRC, repeated stamps and enhanced word tags", () => {
  const lines = Lyrics.parseSynced([
    "[ar:Artist]",
    "[00:01.00]Hello world",
    "[00:04.50][00:10.00]Again",
    "[00:07.00]<00:07.00>Word <00:07.60>by <00:08.10>word",
    "[00:12.00]Final line"
  ].join("\n"))
  assert.deepEqual(lines.map(line => [line.time, line.text]), [
    [1, "Hello world"],
    [4.5, "Again"],
    [7, "Word by word"],
    [10, "Again"],
    [12, "Final line"]
  ])
  assert.deepEqual(lines[2].words.map(word => word.time), [7, 7.6, 8.1])
})

test("applies a positive LRC offset earlier, as the spec says", () => {
  const lines = Lyrics.parseSynced("[offset:500]\n[00:01.00]Hello\n[00:02.00]World")
  assert.equal(lines[0].time, 0.5)
  assert.equal(lines[1].time, 1.5)
})

test("parses centisecond and millisecond fractions", () => {
  const lines = Lyrics.parseSynced("[00:01.5]Half\n[00:02:25]Quarter")
  assert.equal(lines[0].time, 1.5)
  assert.equal(lines[1].time, 2.25)
})

test("finds the line and the word being sung", () => {
  const built = Lyrics.build({
    syncedLyrics: "[00:01.00]Hello world\n[00:04.00]Second line",
    duration: 10
  }, "k")
  assert.equal(Lyrics.activeLine(built.lines, 0.5), -1)
  assert.equal(Lyrics.activeLine(built.lines, 1.2), 0)
  assert.equal(Lyrics.activeLine(built.lines, 5), 1)
  const progress = Lyrics.wordProgress(built.lines[0], 1.5)
  assert.equal(progress.index, 0)
  assert.ok(progress.fraction > 0 && progress.fraction < 1)
})

test("spreads plain LRC words across the line so each one can light up", () => {
  const built = Lyrics.build({
    syncedLyrics: "[00:00.00]One two three four\n[00:08.00]Next",
    duration: 12
  }, "k")
  const words = built.lines[0].words
  assert.equal(words.length, 4)
  assert.ok(words[0].time <= words[1].time)
  assert.ok(words[3].time < 5, "the last word should not wait for an instrumental gap")
  assert.ok(words[3].end <= 5.5)
  assert.equal(built.plain, "")
})

test("plain-only records still produce lyrics, and instrumentals are marked", () => {
  const plain = Lyrics.build({ plainLyrics: "Words without times" }, "k")
  assert.equal(plain.lines.length, 0)
  assert.equal(plain.plain, "Words without times")
  assert.equal(plain.empty, false)
  const instrumental = Lyrics.build({ instrumental: true }, "k")
  assert.equal(instrumental.instrumental, true)
  assert.equal(instrumental.empty, false)
})

test("chooses the synced upload closest to the playing length", () => {
  const results = [
    { trackName: "Song", artistName: "Artist", duration: 260, syncedLyrics: "[00:01.00]x" },
    { trackName: "Song", artistName: "Artist", duration: 201, syncedLyrics: "[00:01.00]x" },
    { trackName: "Different", artistName: "Artist", duration: 201, syncedLyrics: "[00:01.00]x" }
  ]
  assert.equal(Lyrics.pickCandidate(results, "Artist", "Song", 200).duration, 201)
})

test("accepts a non-Latin title and rejects a different song", () => {
  const results = [
    { trackName: "こんにちは", artistName: "歌手", duration: 210, syncedLyrics: "[00:01.00]x" },
    { trackName: "Something Else", artistName: "歌手", duration: 210, syncedLyrics: "[00:01.00]x" }
  ]
  assert.equal(Lyrics.pickCandidate(results, "歌手", "こんにちは", 210).trackName, "こんにちは")
  assert.equal(Lyrics.pickCandidate(results, "歌手", "Unknown Song", 210), null)
})

test("bounds a fetched record and recognises the documented shape", () => {
  const long = Array.from({ length: 400 }, (_, i) => `[${String(Math.floor(i / 60)).padStart(2, "0")}:${String(i % 60).padStart(2, "0")}.00]line ${i}`).join("\n")
  const built = Lyrics.build({ syncedLyrics: long, duration: 420 }, "k")
  assert.equal(built.lines.length, 300)
  assert.ok(Lyrics.isRecord({ syncedLyrics: "[00:01.00]x" }))
  assert.ok(Lyrics.isRecord({ plainLyrics: "x" }))
  assert.ok(Lyrics.isRecord({ instrumental: true }))
  assert.ok(!Lyrics.isRecord({ code: 404 }))
  assert.ok(!Lyrics.isRecord(null))
})

test("cache keys keep non-Latin text rather than colliding on empty ASCII", () => {
  assert.notEqual(Lyrics.cacheKey("こんにちは", "歌手", "", 200), Lyrics.cacheKey("さようなら", "歌手", "", 200))
})
