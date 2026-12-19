const test = require("node:test")
const assert = require("node:assert/strict")
const { spawn } = require("node:child_process")
const net = require("node:net")
const { mkdtempSync, rmSync } = require("node:fs")
const { tmpdir } = require("node:os")
const { join } = require("node:path")
const { pathToFileURL } = require("node:url")

const SCRIPT = join(__dirname, "..", "mpv-ipc.py")

async function fixture(t, overrides = {}) {
  const dir = mkdtempSync(join(tmpdir(), "oma-island-mpv-"))
  const socketPath = join(dir, "mpv.sock")
  const received = []
  const properties = {
    "media-title": "Video title",
    "time-pos": 47.25,
    duration: 120,
    pause: false,
    "loop-file": "no",
    ...overrides
  }
  const server = net.createServer(socket => {
    let buffer = ""
    socket.setEncoding("utf8")
    socket.on("data", chunk => {
      buffer += chunk
      while (buffer.includes("\n")) {
        const index = buffer.indexOf("\n")
        const request = JSON.parse(buffer.slice(0, index))
        buffer = buffer.slice(index + 1)
        received.push(request.command)
        const command = request.command
        const available = command[0] !== "get_property"
          || (Object.hasOwn(properties, command[1]) && properties[command[1]] !== undefined)
        const data = command[0] === "get_property" ? properties[command[1]] : null
        socket.write(JSON.stringify({
          request_id: request.request_id,
          error: available ? "success" : "property unavailable",
          ...(available ? { data } : {})
        }) + "\n")
      }
    })
  })
  await new Promise((resolve, reject) => {
    server.once("error", reject)
    server.listen(socketPath, resolve)
  })
  t.after(async () => {
    await new Promise(resolve => server.close(resolve))
    rmSync(dir, { recursive: true, force: true })
  })

  function run(action, ...args) {
    return new Promise((resolve, reject) => {
      const child = spawn("python3", [SCRIPT, socketPath, action, ...args], {
        env: { ...process.env, XDG_CACHE_HOME: dir }
      })
      let stdout = ""
      let stderr = ""
      child.stdout.setEncoding("utf8").on("data", text => { stdout += text })
      child.stderr.setEncoding("utf8").on("data", text => { stderr += text })
      child.once("error", reject)
      child.once("close", code => resolve({ code, stdout, stderr }))
    })
  }

  return { received, run, thumbnailPath: join(dir, "oma-island", "mpv-thumbnail.png") }
}

test("reads mpv title, position, duration and pause state over IPC", async t => {
  const mpv = await fixture(t)
  const result = await mpv.run("status")
  assert.equal(result.code, 0, result.stderr)
  assert.deepEqual(JSON.parse(result.stdout), {
    title: "Video title",
    position: 47.25,
    duration: 120,
    paused: false,
    loopFile: "no"
  })
  assert.equal(mpv.received.length, 5)
})

test("keeps status available when an optional mpv property is unavailable", async t => {
  const mpv = await fixture(t, { duration: undefined })
  const result = await mpv.run("status")
  assert.equal(result.code, 0, result.stderr)
  assert.deepEqual(JSON.parse(result.stdout), {
    title: "Video title",
    position: 47.25,
    duration: null,
    paused: false,
    loopFile: "no"
  })
})

test("maps media actions and seeks to mpv IPC commands", async t => {
  const mpv = await fixture(t)
  for (const [action, ...args] of [
    ["toggle"], ["play"], ["previous"], ["next"], ["seek", "53.5"],
    ["repeat", "inf"], ["repeat", "no"]
  ]) {
    const result = await mpv.run(action, ...args)
    assert.equal(result.code, 0, result.stderr)
  }
  assert.deepEqual(mpv.received, [
    ["cycle", "pause"],
    ["set_property", "pause", false],
    ["playlist-prev"],
    ["playlist-next"],
    ["set_property", "time-pos", 53.5],
    ["set_property", "loop-file", "inf"],
    ["set_property", "loop-file", "no"]
  ])
})

test("requests a current-frame thumbnail into the cache", async t => {
  const mpv = await fixture(t)
  const result = await mpv.run("thumbnail")
  assert.equal(result.code, 0, result.stderr)
  assert.deepEqual(JSON.parse(result.stdout), {
    url: pathToFileURL(mpv.thumbnailPath).href
  })
  assert.deepEqual(mpv.received, [[
    "screenshot-to-file",
    mpv.thumbnailPath,
    "video"
  ]])
})
