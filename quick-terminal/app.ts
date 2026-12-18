import { Terminal, type IBufferCell } from "@xterm/headless"
import { readFileSync, readdirSync } from "node:fs"

// The renderer is deliberately quiet: the QML side only ever receives what
// changed. Full-grid JSON was the quick terminal's slow path, so a frame is a
// handful of rich-text rows plus background runs, and unchanged rows are not
// sent at all.

const CONFIRM_ITEMS = [
  { value: "stay", label: "Stay", hint: "enter", detail: "Return to the terminal", tone: "normal" },
  { value: "background", label: "Keep running in background", hint: "b", detail: "Reopen from the pill whenever you need it", tone: "normal" },
  { value: "kill", label: "Fully close (kill)", hint: "k", detail: "Ends the shell and its processes for good", tone: "danger" },
] as const
type ConfirmChoice = (typeof CONFIRM_ITEMS)[number]["value"]
type JsonMessage = { type?: string; [key: string]: unknown }
type BgRun = { x: number; w: number; c: string }
type LinePayload = { y: number; t: string; h: string; b: BgRun[] }
type Hex = `#${string}`
type CellStyle = {
  fg: Hex
  bg: Hex
  bold: boolean
  italic: boolean
  underline: boolean
  strike: boolean
}
type RenderCell = { text: string; width: 0 | 1 | 2; style: CellStyle }

const HOME = process.env.HOME || process.cwd()
const CWD = process.env.OMAISLAND_TERMINAL_CWD || HOME
const SHELL = process.env.SHELL || process.env.ComSpec || "/bin/bash"
const SHELL_NAME = SHELL.replace(/\\/g, "/").split("/").pop()?.toLowerCase() || "shell"

const BASIC_COLORS = [
  "#000000", "#cd3131", "#0dbc79", "#e5e510", "#2472c8", "#bc3fbc", "#11a8cd", "#e5e5e5",
  "#666666", "#f14c4c", "#23d18b", "#f5f543", "#3b8eea", "#d670d6", "#29b8db", "#ffffff",
]

function send(message: unknown): boolean { return process.stdout.write(JSON.stringify(message) + "\n") }
function emitError(message: string) { send({ type: "error", message }) }

let term: Terminal | null = null
let shellProc: Bun.Subprocess | null = null
let renderTimer: ReturnType<typeof setTimeout> | null = null
let renderBackpressure = false
let renderPending = false
let renderHidden = false
// The pane is not visible until QML sends "show", and OSC 52 clipboard writes
// stay off until the user explicitly opts in through settings.
let paneVisible = false
let clipboardWrites = false
let confirmMode = false
let confirmChoice: ConfirmChoice = "stay"
let columns = 80
let rows = 24
let palette: Record<string, string> = {}

// One recent signature per row: unchanged rows are not serialised again.
let rowSignatures: string[] = []
let lastMeta = ""
let forceFull = true

// Background-session watchdog. While the pill is hidden, poll the shell's
// children so the collapsed pill can show that work is still going on.
let pulseTimer: ReturnType<typeof setInterval> | null = null
let runningSince = 0

const EMPTY_STYLE: CellStyle = {
  fg: "#ffffff", bg: "#000000", bold: false, italic: false, underline: false, strike: false,
}

function themeFg(): Hex { return (palette.fg || "#ffffff") as Hex }
function themeBg(): Hex { return (palette.bg || "#000000") as Hex }
function themeDim(): Hex { return (palette.dim || "#a1a1a1") as Hex }
function themeAccent(): Hex { return (palette.accent || "#3291ff") as Hex }
function themeChip(): Hex { return (palette.chip || "#292929") as Hex }
function themeSuccess(): Hex { return (palette.success || "#23d18b") as Hex }
function themeUrgent(): Hex { return (palette.urgent || "#f14c4c") as Hex }
function themeOrange(): Hex { return (palette.orange || "#f5a623") as Hex }

function paletteColor(index: number): Hex {
  const n = Math.max(0, Math.min(255, Math.floor(Number(index) || 0)))
  if (n < 16) return BASIC_COLORS[n]! as Hex
  if (n < 232) {
    const value = n - 16
    const component = (level: number) => level === 0 ? 0 : 55 + level * 40
    const hex = (part: number) => part.toString(16).padStart(2, "0")
    return ("#" + hex(component(Math.floor(value / 36))) + hex(component(Math.floor((value % 36) / 6))) + hex(component(value % 6))) as Hex
  }
  const gray = Math.round(8 + (n - 232) * 10).toString(16).padStart(2, "0")
  return ("#" + gray + gray + gray) as Hex
}

function parseHex(value: string): [number, number, number] {
  const raw = value.replace("#", "")
  if (raw.length >= 6) return [parseInt(raw.slice(0, 2), 16), parseInt(raw.slice(2, 4), 16), parseInt(raw.slice(4, 6), 16)]
  return [255, 255, 255]
}

function mixColor(value: string, other: string, amount: number): Hex {
  const a = parseHex(value)
  const b = parseHex(other)
  const t = Math.max(0, Math.min(1, amount))
  const hex = (n: number) => Math.round(n).toString(16).padStart(2, "0")
  return ("#" + hex(a[0] * (1 - t) + b[0] * t) + hex(a[1] * (1 - t) + b[1] * t) + hex(a[2] * (1 - t) + b[2] * t)) as Hex
}

function resolveColor(value: string | number, fallback: Hex): Hex {
  if (typeof value === "number") return paletteColor(value)
  if (value === "default" || value === "") return fallback
  if (value[0] === "#") return (value.length === 9 ? "#" + value.slice(3) : value) as Hex
  return value as Hex
}

function cellColor(cell: IBufferCell, kind: "fg" | "bg"): Hex {
  const rgb = kind === "fg" ? cell.isFgRGB() : cell.isBgRGB()
  const isPalette = kind === "fg" ? cell.isFgPalette() : cell.isBgPalette()
  const value = kind === "fg" ? cell.getFgColor() : cell.getBgColor()
  if (rgb) return ("#" + Math.max(0, value).toString(16).padStart(6, "0").slice(-6)) as Hex
  if (isPalette) return paletteColor(value)
  return kind === "fg" ? themeFg() : themeBg()
}

function normalizeCell(cell: IBufferCell): RenderCell {
  const fg = cellColor(cell, "fg")
  const bg = cellColor(cell, "bg")
  const inverse = cell.isInverse() !== 0
  let effectiveFg = inverse ? bg : fg
  const effectiveBg = inverse ? fg : bg
  if (cell.isDim() !== 0) effectiveFg = mixColor(effectiveFg, effectiveBg, 0.55)
  const width = cell.getWidth() === 0 ? 0 : cell.getWidth() === 2 ? 2 : 1
  return {
    text: width === 0 ? "" : (cell.getChars() || " "),
    width,
    style: {
      fg: effectiveFg,
      bg: effectiveBg,
      bold: cell.isBold() !== 0,
      italic: cell.isItalic() !== 0,
      underline: cell.isUnderline() !== 0,
      strike: cell.isStrikethrough() !== 0,
    },
  }
}

function sameStyle(a: CellStyle, b: CellStyle): boolean {
  return a.fg === b.fg && a.bg === b.bg && a.bold === b.bold && a.italic === b.italic
    && a.underline === b.underline && a.strike === b.strike
}

function escapeHtml(value: string): string {
  let out = ""
  for (const char of value) {
    if (char === "&") out += "&amp;"
    else if (char === "<") out += "&lt;"
    else if (char === ">") out += "&gt;"
    else if (char === " ") out += "\u00a0"
    else out += char
  }
  return out
}

function spanHtml(value: string, style: CellStyle): string {
  let inner = escapeHtml(value)
  if (style.strike) inner = "<s>" + inner + "</s>"
  if (style.underline) inner = "<u>" + inner + "</u>"
  if (style.italic) inner = "<i>" + inner + "</i>"
  if (style.bold) inner = "<b>" + inner + "</b>"
  return '<font color="' + style.fg + '">' + inner + "</font>"
}

function lineFromCells(cells: RenderCell[], totalColumns: number, y: number, baseBg: Hex = themeBg()): LinePayload {
  let last = totalColumns - 1
  while (last >= 0) {
    const cell = cells[last]
    if (cell && (cell.text.trim() !== "" || cell.style.bg !== baseBg)) break
    last--
  }
  let html = ""
  let plain = ""
  const backgrounds: BgRun[] = []
  let current: CellStyle | null = null
  let run = ""
  const flush = () => {
    if (current && run !== "") { html += spanHtml(run, current); plain += run; run = "" }
  }
  for (let x = 0; x <= last; x++) {
    const cell = cells[x] ?? { text: " ", width: 1 as const, style: EMPTY_STYLE }
    if (cell.width === 0) continue
    if (!current || !sameStyle(current, cell.style)) { flush(); current = cell.style }
    run += cell.text || " "
    if (cell.style.bg !== baseBg) {
      const previous = backgrounds[backgrounds.length - 1]
      if (previous && previous.c === cell.style.bg && previous.x + previous.w === x) previous.w++
      else backgrounds.push({ x, w: 1, c: cell.style.bg })
    }
  }
  flush()
  return { y, t: plain, h: html, b: backgrounds }
}

function bufferLine(y: number): RenderCell[] {
  const cells: RenderCell[] = []
  if (!term) return cells
  const buffer = term.buffer.active
  const line = buffer.getLine(buffer.viewportY + y)
  const reusable = buffer.getNullCell()
  for (let x = 0; x < term.cols; x++) {
    const cell = line?.getCell(x, reusable)
    cells.push(cell ? normalizeCell(cell) : { text: " ", width: 1 as const, style: EMPTY_STYLE })
  }
  return cells
}

function fullRow(y: number): LinePayload { return lineFromCells(bufferLine(y), term?.cols ?? columns, y) }

function dirtyRows(force: boolean): LinePayload[] {
  if (!term) return []
  const list: LinePayload[] = []
  for (let y = 0; y < term.rows; y++) {
    const payload = fullRow(y)
    const signature = payload.h + "|" + payload.b.map((run) => run.x + ":" + run.w + ":" + run.c).join(",")
    if (force || signature !== rowSignatures[y]) { rowSignatures[y] = signature; list.push(payload) }
  }
  return list
}

function processSnapshot(): { running: boolean; commands: string[] } {
  const proc = shellProc
  if (!proc?.pid) return { running: false, commands: [] }
  const stat = readStat(proc.pid)
  const commands: string[] = []
  let cursor = [proc.pid]
  for (let depth = 0; depth < 4 && commands.length < 6; depth++) {
    const next: number[] = []
    for (const pid of cursor) {
      for (const child of childPids(pid)) {
        const name = comm(child)
        if (name && !commands.includes(name)) commands.push(name)
        next.push(child)
      }
    }
    cursor = next
    if (cursor.length === 0) break
  }
  if (stat && stat.tpgid > 0 && stat.tpgid !== stat.pgrp) {
    const name = comm(stat.tpgid)
    if (name && !commands.includes(name)) commands.unshift(name)
  }
  return { running: commands.length > 0, commands }
}

type ProcStat = { state: string; ppid: number; pgrp: number; tpgid: number }

function readStat(pid: number): ProcStat | null {
  try {
    const value = readFileSync(`/proc/${pid}/stat`, "utf8")
    const rest = value.slice(value.lastIndexOf(")") + 2).split(" ")
    return {
      state: rest[0] || "?",
      ppid: Number(rest[1]) || 0,
      pgrp: Number(rest[2]) || 0,
      tpgid: Number(rest[5]) || 0,
    }
  } catch { return null }
}

function childPids(pid: number): number[] {
  try {
    const value = readFileSync(`/proc/${pid}/task/${pid}/children`, "utf8").trim()
    return value === "" ? [] : value.split(/\s+/).map(Number).filter((value) => value > 0)
  } catch { return [] }
}

function comm(pid: number): string {
  try { return readFileSync(`/proc/${pid}/comm`, "utf8").trim() } catch { return "" }
}

const SELF_PGID = readStat(process.pid)?.pgrp ?? 0

// The shell runs in its own session, and interactive job control puts each
// foreground/background job in its own process group. Snapshot the whole
// descendant tree so killing the session also reaches children that moved to
// another group, instead of leaving orphaned jobs behind.
function snapshotProcessTree(rootPid: number): { pids: number[]; pgids: number[] } {
  const table = new Map<number, ProcStat>()
  let entries: string[] = []
  try { entries = readdirSync("/proc") } catch { /* /proc unavailable */ }
  for (const name of entries) {
    if (!/^\d+$/.test(name)) continue
    const pid = Number(name)
    const stat = readStat(pid)
    if (stat) table.set(pid, stat)
  }
  const children = new Map<number, number[]>()
  for (const [pid, stat] of table) {
    if (stat.ppid <= 0) continue
    const list = children.get(stat.ppid)
    if (list) list.push(pid)
    else children.set(stat.ppid, [pid])
  }
  const pids: number[] = []
  const seen = new Set<number>()
  const queue = [rootPid]
  while (queue.length > 0) {
    const pid = queue.shift()!
    if (seen.has(pid) || pid <= 1) continue
    seen.add(pid)
    pids.push(pid)
    for (const child of children.get(pid) ?? []) queue.push(child)
  }
  const pidSet = new Set(pids)
  const pgids = new Set<number>()
  for (const pid of pids) {
    const stat = table.get(pid) ?? readStat(pid)
    if (!stat) continue
    // Only signal groups that are led by a process in our tree; never touch
    // the sidecar's own group or the desktop shell's group.
    if (stat.pgrp > 1 && stat.pgrp !== SELF_PGID && pidSet.has(stat.pgrp)) pgids.add(stat.pgrp)
  }
  return { pids, pgids: [...pgids] }
}

function signalTree(tree: { pids: number[]; pgids: number[] }, signal: string) {
  for (const pgid of tree.pgids) { try { process.kill(-pgid, signal as NodeJS.Signals) } catch { /* gone */ } }
  for (const pid of tree.pids) { try { process.kill(pid, signal as NodeJS.Signals) } catch { /* gone */ } }
}

function processAlive(pid: number): boolean {
  const stat = readStat(pid)
  return stat !== null && stat.state !== "Z"
}

function sleepSync(ms: number) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms)
}

// ---- Frame transport -------------------------------------------------------

function renderedScreen(): string {
  if (!term) return ""
  const lines: string[] = []
  const buffer = term.buffer.active
  for (let y = 0; y < term.rows; y++) lines.push(buffer.getLine(buffer.viewportY + y)?.translateToString(true) ?? "")
  return lines.join("\n").replace(/\n+$/, "")
}

function copyOutput() { send({ type: "copy", text: renderedScreen(), explicit: true }) }

function statusText() { return shellProc ? (confirmMode ? "close?" : "running") : "shell exited" }

// Session summary for the escape menu: what the pill should say under the
// title, straight from the same snapshot the background pill uses.
function menuState(): { label: string; commands: string[]; elapsed: number } {
  const info = processSnapshot()
  if (info.running && runningSince === 0) runningSince = Date.now()
  if (!info.running) runningSince = 0
  return {
    label: shellProc ? (info.running ? "running" : "shell idle") : "shell exited",
    commands: info.commands,
    elapsed: runningSince > 0 ? Math.floor((Date.now() - runningSince) / 1000) : 0,
  }
}

function renderNow() {
  if (!term || renderHidden) return
  if (renderBackpressure) { renderPending = true; return }
  const buffer = term.buffer.active
  const size = term.cols + "x" + term.rows
  const meta = size + "|" + buffer.cursorX + "," + buffer.cursorY + "|" + statusText() + "|" + (shellProc !== null) + "|" + confirmMode + "|" + term.modes.applicationCursorKeysMode
  if (confirmMode) {
    const state = menuState()
    const key = meta + "|" + confirmChoice + "|" + state.label + "|" + state.commands.join(",")
    if (!forceFull && key === lastMeta) return
    lastMeta = key
    forceFull = false
    send({
      type: "frame", columns: term.cols, rows: term.rows, cursor: null,
      status: "close?", running: shellProc !== null, background: 0, confirm: true,
      applicationCursor: term.modes.applicationCursorKeysMode, shell: SHELL_NAME, cwd: CWD,
      full: false, lines: [], dimmed: true,
      // The menu is a native QML surface. The sidecar only sends the content and
      // which row is selected; the pill owns the typography, motion and clicks.
      menu: {
        title: "Close terminal?",
        shell: SHELL_NAME, cwd: CWD,
        state: state.label, commands: state.commands, elapsed: state.elapsed,
        selected: Math.max(0, CONFIRM_ITEMS.findIndex((item) => item.value === confirmChoice)),
        items: CONFIRM_ITEMS.map(({ value, label, detail, hint, tone }) => ({ value, label, detail, hint, tone })),
      },
    })
    return
  }
  const lines = dirtyRows(forceFull)
  if (!forceFull && lines.length === 0 && meta === lastMeta) return
  lastMeta = meta
  const wasFull = forceFull
  forceFull = false
  send({
    type: "frame", columns: term.cols, rows: term.rows, cursor: { x: buffer.cursorX, y: buffer.cursorY },
    status: statusText(), running: shellProc !== null, background: 0, confirm: false,
    applicationCursor: term.modes.applicationCursorKeysMode, shell: SHELL_NAME, cwd: CWD,
    full: wasFull, lines, dimmed: false, menu: null,
  })
}

function render() {
  if (renderHidden) return
  if (renderTimer || renderBackpressure) { renderPending = true; return }
  // xterm parses asynchronously. Wait a blink of an eye, coalesce a burst of
  // PTY chunks, then draw once.
  renderTimer = setTimeout(() => { renderTimer = null; renderNow() }, 8)
  renderTimer.unref?.()
}

function shellWrite(data: string | Uint8Array) {
  try { shellProc?.terminal?.write(data) } catch { /* session is closing */ }
}

function shellPaste(value: string) {
  const safe = value.replace(/\x1B\[201~/g, "")
  if (term?.modes.bracketedPasteMode) shellWrite("\x1B[200~" + safe + "\x1B[201~")
  else shellWrite(safe)
}

function cancelConfirmation() { confirmMode = false; forceFull = true; rowSignatures = []; render() }
function selectConfirmation(value: string) {
  if (!confirmMode) return
  const item = CONFIRM_ITEMS.find((entry) => entry.value === value)
  if (!item || item.value === confirmChoice) return
  confirmChoice = item.value
  forceFull = true
  render()
}
function chooseConfirmationValue(value: string) {
  if (!confirmMode) return
  const item = CONFIRM_ITEMS.find((entry) => entry.value === value)
  if (item) chooseConfirmation(item.value)
}
function openConfirmation() {
  confirmMode = true; confirmChoice = "stay"
  const info = processSnapshot()
  if (info.running && runningSince === 0) runningSince = Date.now()
  forceFull = true
  render()
}
function chooseConfirmation(choice: ConfirmChoice) {
  confirmMode = false
  forceFull = true
  if (choice === "background") {
    const info = processSnapshot()
    renderHidden = true
    paneVisible = false
    send({ type: "close", running: info.running, commands: info.commands })
    startPulse()
    return
  }
  if (choice === "kill") { send({ type: "kill" }); killShell(); return }
  rowSignatures = []
  render()
}

function confirmationKey(shortcut: string) {
  if (shortcut === "escape") { cancelConfirmation(); return }
  if (shortcut === "enter" || shortcut === "space") { chooseConfirmation(confirmChoice); return }
  if (shortcut === "b") { chooseConfirmation("background"); return }
  if (shortcut === "k") { chooseConfirmation("kill"); return }
  if (shortcut === "s") { chooseConfirmation("stay"); return }
  if (shortcut === "up") { confirmChoice = CONFIRM_ITEMS[(CONFIRM_ITEMS.findIndex((item) => item.value === confirmChoice) + CONFIRM_ITEMS.length - 1) % CONFIRM_ITEMS.length]!.value; render(); return }
  if (shortcut === "down") { confirmChoice = CONFIRM_ITEMS[(CONFIRM_ITEMS.findIndex((item) => item.value === confirmChoice) + 1) % CONFIRM_ITEMS.length]!.value; render(); return }
  if (shortcut === "ctrl+c") cancelConfirmation()
}

function killShell() {
  const proc = shellProc
  shellProc = null
  if (proc?.pid) {
    const tree = snapshotProcessTree(proc.pid)
    signalTree(tree, "SIGTERM")
    try { proc.terminal?.close() } catch { /* gone */ }
    // Give jobs a brief moment to exit cleanly, then make sure anything that
    // ignored SIGTERM/SIGHUP is gone before the sidecar itself stops.
    const deadline = Date.now() + 160
    while (Date.now() < deadline && tree.pids.some(processAlive)) sleepSync(10)
    const survivors = tree.pids.filter(processAlive)
    for (const pid of survivors) { try { process.kill(pid, "SIGKILL") } catch { /* gone */ } }
    for (const pgid of tree.pgids) { try { process.kill(-pgid, "SIGKILL") } catch { /* gone */ } }
  } else if (proc) { try { proc.kill("SIGTERM") } catch { /* gone */ } }
  stopPulse()
  runningSince = 0
  render()
}

function clearTerminal() {
  if (term) { term.clear(); term.write("\x1B[2J\x1B[H", () => { forceFull = true; rowSignatures = []; render() }) }
}

function startShell() {
  if (!term || shellProc) return
  const args = SHELL_NAME === "bash" ? ["-i"] : ["-l"]
  const env = { ...process.env, TERM: "xterm-256color", COLORTERM: "truecolor", SHELL, COLUMNS: String(columns), LINES: String(rows), PWD: CWD }
  try {
    const proc = Bun.spawn([SHELL, ...args], {
      cwd: CWD, env,
      terminal: {
        cols: columns, rows, name: "xterm-256color",
        data(_terminal, data) { term?.write(data, () => render()) },
      },
    })
    shellProc = proc
    proc.exited.then((code: number) => {
      if (shellProc !== proc) return
      shellProc = null
      stopPulse()
      send({ type: "shell-exit", code }); forceFull = true; rowSignatures = []; render()
    }).catch(() => { if (shellProc === proc) shellProc = null; stopPulse(); render() })
  } catch (error) { emitError(error instanceof Error ? error.message : String(error)) }
}

function init(message: JsonMessage) {
  columns = Math.max(1, Math.floor(Number(message.columns) || 80))
  rows = Math.max(1, Math.floor(Number(message.rows) || 24))
  palette = stringPalette(message.palette)
  clipboardWrites = message.clipboardWrites === true
  paneVisible = false
  term = new Terminal({ cols: columns, rows, scrollback: 5000, allowProposedApi: true, cursorBlink: true })
  term.onData((data) => shellWrite(data))
  term.parser.registerOscHandler(52, (data: string) => {
    // OSC 52 lets any program printing to the terminal replace the desktop
    // clipboard. Consume it silently unless the user opted in and the pane
    // is actually visible; explicit copy actions are separate messages.
    if (!clipboardWrites || renderHidden || !paneVisible) return true
    try {
      const payload = data.slice(data.indexOf(";") + 1)
      const copied = payload === "" ? "" : Buffer.from(payload, "base64").toString("utf8")
      if (copied) send({ type: "copy", text: copied, automatic: true })
    } catch { /* malformed OSC 52 */ }
    return true
  })
  forceFull = true
  rowSignatures = []
  startShell()
  render()
}

function resize(columnsValue: number, rowsValue: number) {
  columns = Math.max(1, Math.floor(columnsValue) || 80)
  rows = Math.max(1, Math.floor(rowsValue) || 24)
  term?.resize(columns, rows)
  shellProc?.terminal?.resize(columns, rows)
  forceFull = true
  rowSignatures = []
  render()
}

function showTerminal() {
  stopPulse()
  renderHidden = false
  paneVisible = true
  if (!shellProc) startShell()
  forceFull = true
  rowSignatures = []
  render()
}

// ---- Hidden-session heartbeat ---------------------------------------------

function pollHidden() {
  if (renderHidden === false) return
  if (!shellProc) {
    stopPulse()
    send({ type: "status", alive: false, running: false, commands: [], elapsed: 0 })
    return
  }
  const info = processSnapshot()
  if (info.running && runningSince === 0) runningSince = Date.now()
  if (!info.running) runningSince = 0
  send({
    type: "status",
    alive: shellProc !== null,
    running: info.running,
    commands: info.commands,
    elapsed: runningSince > 0 ? Math.floor((Date.now() - runningSince) / 1000) : 0,
  })
}

function startPulse() {
  if (pulseTimer) return
  pollHidden()
  pulseTimer = setInterval(pollHidden, 1200)
  pulseTimer.unref?.()
}

function stopPulse() {
  if (pulseTimer) { clearInterval(pulseTimer); pulseTimer = null }
}

function stringPalette(value: unknown): Record<string, string> {
  if (!value || typeof value !== "object") return {}
  const result: Record<string, string> = {}
  for (const [key, entry] of Object.entries(value)) if (typeof entry === "string") result[key] = entry
  return result
}

let inputBuffer = ""
process.stdin.setEncoding("utf8")
process.stdin.on("data", (chunk: string) => {
  inputBuffer += chunk
  let newline = inputBuffer.indexOf("\n")
  while (newline >= 0) {
    const line = inputBuffer.slice(0, newline)
    inputBuffer = inputBuffer.slice(newline + 1)
    newline = inputBuffer.indexOf("\n")
    if (line.trim() === "") continue
    try {
      const message = JSON.parse(line) as JsonMessage
      switch (message.type) {
        case "init": init(message); break
        case "settings": clipboardWrites = message.clipboardWrites === true; break
        case "resize": resize(Number(message.columns), Number(message.rows)); break
        case "press": if (confirmMode) confirmationKey(String(message.shortcut || "")); break
        case "escape": if (confirmMode) cancelConfirmation(); else openConfirmation(); break
        case "input": shellWrite(String(message.data || "")); break
        case "type": shellWrite(String(message.text || message.data || "")); break
        case "paste": shellPaste(String(message.text || "")); break
        case "menu-select": selectConfirmation(String(message.value || "")); break
        case "menu-choose": chooseConfirmationValue(String(message.value || "")); break
        case "cancel": shellWrite("\x03"); break
        case "clear": clearTerminal(); break
        case "copy": copyOutput(); break
        case "kill": killShell(); break
        case "quit": killShell(); process.exit(0); break
        case "hide": {
          renderHidden = true; paneVisible = false; renderPending = false
          if (renderTimer) { clearTimeout(renderTimer); renderTimer = null }
          // Hiding the pill dismisses the Escape menu. Otherwise reopening a
          // background session would land back in the old confirmation.
          if (confirmMode) { confirmMode = false; confirmChoice = "stay"; forceFull = true; rowSignatures = [] }
          startPulse()
          break
        }
        case "show": showTerminal(); break
        default: emitError(`unknown message type: ${String(message.type || "")}`)
      }
    } catch (error) { emitError(error instanceof Error ? error.message : String(error)) }
  }
})
process.stdout.on("drain", () => { renderBackpressure = false; if (renderPending && !renderHidden) { renderPending = false; render() } })
process.stdin.on("end", () => { killShell(); process.exit(0) })
process.on("SIGHUP", () => { killShell(); process.exit(129) })
process.on("SIGINT", () => { killShell(); process.exit(130) })
process.on("SIGTERM", () => { killShell(); process.exit(143) })
