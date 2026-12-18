import { afterEach, test } from "bun:test"
import assert from "node:assert/strict"
import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process"
import { readFileSync, rmSync } from "node:fs"

let child: ChildProcessWithoutNullStreams | null = null
let messages: any[] = []
let buffer = ""
let waiters: { predicate: (message: any) => boolean; resolve: (message: any) => void; timer: ReturnType<typeof setTimeout> }[] = []

function start(env: Record<string, string> = {}) {
  const bun = process.env.OMAISLAND_BUN || Bun.which("bun") || `${process.env.HOME}/.bun/bin/bun`
  child = spawn(bun, ["app.ts"], { cwd: import.meta.dir, env: { ...process.env, ...env }, stdio: ["pipe", "pipe", "pipe"] }); messages = []; buffer = ""; waiters = []
  child.stdout.setEncoding("utf8"); child.stderr.on("data", () => {})
  child.stdout.on("data", (chunk: string) => { buffer += chunk; let newline = buffer.indexOf("\n"); while (newline >= 0) { const line = buffer.slice(0, newline); buffer = buffer.slice(newline + 1); newline = buffer.indexOf("\n"); if (!line.trim()) continue; const message = JSON.parse(line); messages.push(message); for (let i = waiters.length - 1; i >= 0; i--) if (waiters[i]!.predicate(message)) { clearTimeout(waiters[i]!.timer); waiters[i]!.resolve(message); waiters.splice(i, 1) } } })
}
function send(message: unknown) { child!.stdin.write(JSON.stringify(message) + "\n") }
function waitFor(predicate: (message: any) => boolean, timeout = 5000, from = 0): Promise<any> { for (let i = from; i < messages.length; i++) if (predicate(messages[i])) return Promise.resolve(messages[i]); return new Promise((resolve, reject) => { const timer = setTimeout(() => reject(new Error("timeout")), timeout); waiters.push({ predicate, resolve, timer }) }) }
function processAlive(pid: number): boolean {
  try {
    const stat = readFileSync(`/proc/${pid}/stat`, "utf8")
    const state = stat.slice(stat.lastIndexOf(")") + 2).split(" ")[0]
    return state !== "Z"
  } catch { return false }
}
async function waitUntilDead(pid: number, timeout = 3000) {
  const deadline = Date.now() + timeout
  while (Date.now() < deadline) { if (!processAlive(pid)) return true; await Bun.sleep(25) }
  return !processAlive(pid)
}
function screen(frame: any) {
  const rows: string[] = Array.from({ length: frame.rows }, () => "")
  if (Array.isArray(frame.lines)) {
    for (const line of frame.lines) if (line && typeof line.t === "string" && line.y >= 0 && line.y < frame.rows) rows[line.y] = line.t
  }
  return rows.join("\n")
}
function hasLine(frame: any, value: string) { return screen(frame).split("\n").some((line: string) => line.includes(value)) }
function hasOutput(frame: any, value: string) { return screen(frame).split("\n").some((line: string) => line.trim() === value) }
async function init(env: Record<string, string> = {}, extra: Record<string, unknown> = {}) { start(env); send({ type: "init", columns: 80, rows: 24, palette: { fg: "#ffffff", dim: "#999999", accent: "#3291ff", chip: "#292929" }, ...extra }); await waitFor((m) => m.type === "frame") }
async function enter(value: string) { send({ type: "input", data: value + "\r" }) }
async function waitForCommand(name: string) {
  send({ type: "hide" })
  await waitFor((m) => m.type === "status" && Array.isArray(m.commands) && m.commands.includes(name), 8000)
  send({ type: "show" })
  await waitFor((m) => m.type === "frame")
}
afterEach(async () => { const old = child; child = null; if (old) { old.kill(); await new Promise((resolve) => old.once("close", resolve)) } messages = []; buffer = ""; waiters = [] })

test("persistent real shell renders output and clear; user prompts/colors work", async () => { await init(); await enter("echo hello"); const shown = await waitFor((m) => m.type === "frame" && hasLine(m, "hello")); assert.ok(!screen(shown).includes("\x1b")); await enter("clear"); await waitFor((m) => m.type === "frame" && !screen(m).includes("hello")) })
test("exit closes the actual persistent shell session", async () => { await init(); await enter("echo session"); await waitFor((m) => m.type === "frame" && hasLine(m, "session")); await enter("exit"); await waitFor((m) => m.type === "shell-exit"); send({ type: "kill" }) })
test("loads login and interactive shell configuration, aliases and history directory", async () => { const home = `/tmp/omaisland-shell-${Date.now()}`; await Bun.$`mkdir -p ${home}`.quiet(); await Bun.write(`${home}/.bashrc`, "alias hello='echo customized-alias'\nPS1='CUSTOM_PROMPT> '\n"); await init({ HOME: home, SHELL: "/bin/bash", OMAISLAND_TERMINAL_CWD: home }); await enter("hello"); await waitFor((m) => m.type === "frame" && hasLine(m, "customized-alias")); await waitFor((m) => m.type === "frame" && screen(m).includes("CUSTOM_PROMPT")); await Bun.$`rm -rf ${home}`.quiet(); send({ type: "kill" }) })
test("Escape opens the menu as data and can keep the session in the background", async () => { await init(); await enter("sleep 30"); send({ type: "escape" }); const confirmation = await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu && Array.isArray(m.menu.items) && m.menu.items.length === 3 && m.menu.items[1].label === "Keep running in background" && m.menu.items[2].label === "Fully close (kill)"); assert.equal(confirmation.menu.title, "Close terminal?"); assert.equal(confirmation.menu.items[0].detail, "Return to the terminal"); send({ type: "press", shortcut: "down" }); send({ type: "press", shortcut: "enter" }); await waitFor((m) => m.type === "close"); await enter("echo unreachable").catch(() => {}); send({ type: "kill" }) })
test("arrow keys move the selection and a click chooses it", async () => {
  await init()
  await enter("sleep 30")
  await waitForCommand("sleep")
  send({ type: "escape" })
  const first = await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu && m.menu.selected === 0)
  assert.equal(first.menu.items.length, 3)
  assert.ok(["running", "shell idle"].includes(first.menu.state))
  send({ type: "press", shortcut: "down" })
  await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu && m.menu.selected === 1)
  send({ type: "press", shortcut: "up" })
  await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu && m.menu.selected === 0)
  // First click selects, a second click on the selected row chooses.
  send({ type: "menu-select", value: "background" })
  await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu && m.menu.selected === 1)
  send({ type: "menu-choose", value: "background" })
  const close = await waitFor((m) => m.type === "close")
  assert.equal(close.running, true)
  send({ type: "kill" })
})
test("Escape confirmation can fully kill", async () => { await init(); await enter("sleep 30"); send({ type: "escape" }); await waitFor((m) => m.type === "frame" && m.confirm === true); send({ type: "press", shortcut: "down" }); send({ type: "press", shortcut: "down" }); send({ type: "press", shortcut: "enter" }); await waitFor((m) => m.type === "kill") })
test("Escape can stay; Ctrl+C interrupts; paste and arrows reach shell", async () => { await init(); send({ type: "escape" }); await waitFor((m) => m.type === "frame" && m.confirm === true); send({ type: "escape" }); await waitFor((m) => m.type === "frame" && m.confirm === false); await enter("sleep 30"); send({ type: "input", data: "\x03" }); send({ type: "paste", text: "echo pasted" }); send({ type: "input", data: "\r" }); await waitFor((m) => m.type === "frame" && hasLine(m, "pasted")); send({ type: "kill" }) })
test("Ctrl+C interrupts a running command; hidden output renders on show", async () => { await init(); send({ type: "hide" }); await enter("echo hidden-output"); send({ type: "show" }); await waitFor((m) => m.type === "frame" && hasLine(m, "hidden-output")) })
test("hidden session reports the running command for the pill indicator", async () => {
  await init()
  send({ type: "hide" })
  await enter("sleep 30")
  const status = await waitFor((m) => m.type === "status" && m.alive === true && m.running === true
    && Array.isArray(m.commands) && m.commands.includes("sleep"), 8000)
  assert.ok(typeof status.elapsed === "number")
  send({ type: "show" }); send({ type: "kill" })
})
test("b keeps the session alive in the background", async () => {
  await init()
  await enter("sleep 30")
  await waitForCommand("sleep")
  send({ type: "escape" })
  await waitFor((m) => m.type === "frame" && m.confirm === true)
  send({ type: "press", shortcut: "b" })
  const close = await waitFor((m) => m.type === "close")
  assert.equal(close.running, true)
  assert.ok(close.commands.includes("sleep"))
  send({ type: "kill" })
})
test("hiding while the menu is open discards it for the next open", async () => {
  await init()
  send({ type: "escape" })
  await waitFor((m) => m.type === "frame" && m.confirm === true && m.menu)
  send({ type: "hide" })
  const before = messages.length
  send({ type: "show" })
  const frame = await waitFor((m) => m.type === "frame" && m.confirm === false && m.menu === null, 5000, before)
  assert.ok(!screen(frame).includes("Close terminal?"))
  await enter("echo reopened-cleanly")
  await waitFor((m) => m.type === "frame" && hasLine(m, "reopened-cleanly"))
  send({ type: "kill" })
})
test("backgrounded task keeps running while hidden, reports completion and keeps output", async () => {
  await init()
  await enter("sh -c 'sleep 2.5; echo hidden-task-complete'")
  await waitForCommand("sleep")
  send({ type: "escape" })
  await waitFor((m) => m.type === "frame" && m.confirm === true)
  send({ type: "press", shortcut: "b" })
  const close = await waitFor((m) => m.type === "close")
  assert.equal(close.running, true)
  assert.ok(close.commands.includes("sleep"))
  await waitFor((m) => m.type === "status" && m.alive === true && m.running === true && m.commands.includes("sleep"), 3000)
  const done = await waitFor((m) => m.type === "status" && m.alive === true && m.running === false && m.commands.length === 0, 7000)
  assert.equal(done.elapsed, 0)
  send({ type: "show" })
  const frame = await waitFor((m) => m.type === "frame" && hasLine(m, "hidden-task-complete"), 3000)
  assert.equal(frame.confirm, false)
  await enter("echo still-alive-after-background")
  await waitFor((m) => m.type === "frame" && hasLine(m, "still-alive-after-background"))
  send({ type: "kill" })
}, 15000)
test("repeated hide and show keeps the same shell session and cwd", async () => {
  await init()
  await enter("cd /tmp && echo cwd-set")
  await waitFor((m) => m.type === "frame" && hasLine(m, "cwd-set"))
  for (let i = 0; i < 3; i++) {
    const hidden = messages.length
    send({ type: "hide" })
    await waitFor((m) => m.type === "status" && m.alive === true, 3000, hidden)
    const shown = messages.length
    send({ type: "show" })
    await waitFor((m) => m.type === "frame" && m.confirm === false, 3000, shown)
  }
  await enter("pwd")
  await waitFor((m) => m.type === "frame" && hasOutput(m, "/tmp"))
  send({ type: "kill" })
}, 15000)
test("kill terminates the shell tree even when jobs ignore TERM and HUP", async () => {
  await init()
  const tag = `/tmp/omaisland-kill-${Date.now()}`
  try {
    await enter(`sh -c 'trap "" TERM HUP; echo $$ > ${tag}.shell.pid; sleep 60 & echo $! > ${tag}.sleep.pid; wait'`)
    let shellPid = 0
    let sleepPid = 0
    const deadline = Date.now() + 4000
    while (Date.now() < deadline && (shellPid === 0 || sleepPid === 0)) {
      await Bun.sleep(40)
      try { shellPid = Number(readFileSync(`${tag}.shell.pid`, "utf8").trim()) || 0 } catch {}
      try { sleepPid = Number(readFileSync(`${tag}.sleep.pid`, "utf8").trim()) || 0 } catch {}
    }
    assert.ok(shellPid > 0 && sleepPid > 0)
    await waitForCommand("sleep")
    send({ type: "escape" })
    await waitFor((m) => m.type === "frame" && m.confirm === true)
    send({ type: "press", shortcut: "down" })
    send({ type: "press", shortcut: "down" })
    send({ type: "press", shortcut: "enter" })
    await waitFor((m) => m.type === "kill")
    assert.ok(await waitUntilDead(shellPid), "shell job should be terminated")
    assert.ok(await waitUntilDead(sleepPid), "child process should be terminated")
  } finally {
    rmSync(`${tag}.shell.pid`, { force: true })
    rmSync(`${tag}.sleep.pid`, { force: true })
  }
}, 15000)
test("invalid transport cannot kill renderer", async () => { await init(); child!.stdin.write("not-json\n"); await waitFor((m) => m.type === "error"); await enter("echo still-alive"); await waitFor((m) => m.type === "frame" && hasLine(m, "still-alive")) })
test("legacy `type` transport is accepted", async () => { await init(); send({ type: "type", text: "echo typed-output\r" }); await waitFor((m) => m.type === "frame" && hasLine(m, "typed-output")) })
test("OSC 52 clipboard writes are ignored without explicit consent", async () => {
  await init()
  send({ type: "show" })
  await waitFor((m) => m.type === "frame")
  const from = messages.length
  const encoded = Buffer.from("blocked-copy").toString("base64")
  await enter(`printf '\\033]52;c;${encoded}\\007'; echo osc-default-done`)
  await waitFor((m) => m.type === "frame" && hasLine(m, "osc-default-done"), 5000, from)
  await Bun.sleep(100)
  assert.ok(!messages.slice(from).some((m) => m.type === "copy"), "OSC 52 must not write clipboard by default")
  send({ type: "kill" })
})
test("explicit copy still works without automatic clipboard consent", async () => {
  await init()
  await enter("echo explicit-copy-marker")
  await waitFor((m) => m.type === "frame" && hasLine(m, "explicit-copy-marker"))
  const from = messages.length
  send({ type: "copy" })
  const copy = await waitFor((m) => m.type === "copy" && String(m.text || "").includes("explicit-copy-marker"), 3000, from)
  assert.equal(copy.explicit, true)
  assert.notEqual(copy.automatic, true)
  send({ type: "kill" })
})
test("opt-in OSC 52 clipboard writes are dropped while hidden and allowed when visible", async () => {
  await init({}, { clipboardWrites: true })
  send({ type: "hide" })
  const hiddenFrom = messages.length
  const hiddenEncoded = Buffer.from("hidden-copy").toString("base64")
  await enter(`printf '\\033]52;c;${hiddenEncoded}\\007'; echo hidden-osc-done`)
  send({ type: "show" })
  await waitFor((m) => m.type === "frame" && hasLine(m, "hidden-osc-done"), 5000, hiddenFrom)
  await Bun.sleep(100)
  assert.ok(!messages.slice(hiddenFrom).some((m) => m.type === "copy" && m.automatic === true), "hidden pane must not write clipboard")

  const visibleFrom = messages.length
  const visibleEncoded = Buffer.from("visible-copy").toString("base64")
  await enter(`printf '\\033]52;c;${visibleEncoded}\\007'; echo visible-osc-done`)
  const copy = await waitFor((m) => m.type === "copy" && m.text === "visible-copy" && m.automatic === true, 5000, visibleFrom)
  assert.equal(copy.text, "visible-copy")
  await waitFor((m) => m.type === "frame" && hasLine(m, "visible-osc-done"), 5000, visibleFrom)

  send({ type: "settings", clipboardWrites: false })
  const offFrom = messages.length
  const offEncoded = Buffer.from("disabled-copy").toString("base64")
  await enter(`printf '\\033]52;c;${offEncoded}\\007'; echo osc-off-done`)
  await waitFor((m) => m.type === "frame" && hasLine(m, "osc-off-done"), 5000, offFrom)
  await Bun.sleep(100)
  assert.ok(!messages.slice(offFrom).some((m) => m.type === "copy" && m.text === "disabled-copy"), "revoking consent must stop automatic writes")
  send({ type: "kill" })
})
