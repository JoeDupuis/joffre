import { execFileSync } from "node:child_process"
import { mkdirSync, writeFileSync } from "node:fs"
import { spawn } from "node:child_process"

const APP = "ca.joffre.app.dev"
const [ , , game ] = process.argv
const marks = {}
let began = 0
mkdirSync("out", { recursive: true })
const adb = (...args) => execFileSync("adb", args, { maxBuffer: 1 << 26, timeout: 60000 }).toString()
const shell = (...args) => adb("shell", ...args)
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const log = (...words) => console.log(new Date().toISOString(), ...words)
let shots = 0
const shot = (name) => writeFileSync(`out/${String(++shots).padStart(2, "0")}-${name}.png`, execFileSync("adb", [ "exec-out", "screencap", "-p" ], { maxBuffer: 1 << 26 }))

let socket, next = 0
const answers = new Map()
async function connect() {
  const pid = shell("pidof", APP).trim()
  adb("forward", "tcp:9333", `localabstract:webview_devtools_remote_${pid}`)
  for (let i = 0; i < 60; i++) {
    const pages = await fetch("http://127.0.0.1:9333/json").then((r) => r.json()).catch(() => [])
    const page = pages.find(({ type, url }) => type === "page" && url.startsWith("http://localhost:3000"))
    if (page) {
      socket = new WebSocket(page.webSocketDebuggerUrl)
      await new Promise((ok, no) => { socket.onopen = ok; socket.onerror = no })
      socket.onmessage = ({ data }) => { const { id, ...rest } = JSON.parse(data); answers.get(id)?.(rest); answers.delete(id) }
      return
    }
    await sleep(1000)
  }
  throw new Error("no page")
}
const evaluate = (expression) => new Promise((resolve, reject) => {
  const id = ++next
  const late = setTimeout(() => reject(new Error(`no answer: ${expression}`)), 6000)
  answers.set(id, ({ result }) => {
    clearTimeout(late)
    if (result?.exceptionDetails) return reject(new Error(JSON.stringify(result.exceptionDetails)))
    resolve(result?.result?.value)
  })
  socket.send(JSON.stringify({ id, method: "Runtime.evaluate", params: { expression, awaitPromise: true, returnByValue: true, userGesture: true } }))
})
async function until(what, check, seconds = 60) {
  const end = Date.now() + seconds * 1000
  while (Date.now() < end) {
    if (await Promise.resolve().then(check).catch(() => false)) return log("ok:", what)
    await sleep(500)
  }
  shot("stuck")
  throw new Error(`never: ${what}`)
}
function nodes() {
  try {
    shell("uiautomator", "dump", "/sdcard/ui.xml")
    return [ ...shell("cat", "/sdcard/ui.xml").matchAll(/<node [^>]*>/g) ].map(([ node ]) => {
      const [ , x1, y1, x2, y2 ] = node.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/).map(Number)
      return { text: node.match(/ text="([^"]*)"/)[1], label: node.match(/content-desc="([^"]*)"/)[1], x: Math.round((x1 + x2) / 2), y: Math.round((y1 + y2) / 2) }
    })
  } catch (error) { log("dump failed", String(error).slice(0, 200)); return [] }
}
const find = (text) => nodes().find((node) => node.text.toLowerCase() === text.toLowerCase() || node.label.toLowerCase() === text.toLowerCase())
const taps = []
const tap = (x, y) => { if (began) taps.push({ at: (Date.now() - began) / 1000, x, y }); shell("input", "tap", String(x), String(y)) }
function top() {
  const holder = shell("dumpsys", "activity", "top").match(/FrameLayout\{[^}]*?(\d+),(\d+)-\d+,\d+[^}]*page_holder/)
  return holder ? Number(holder[2]) : 0
}
async function tapPage(selector) {
  const spot = await evaluate(`(() => { const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return { x: (r.x + r.width / 2) * devicePixelRatio, y: (r.y + r.height / 2) * devicePixelRatio } })()`)
  tap(Math.round(spot.x), Math.round(spot.y + top()))
}
const people = () => evaluate(`import("call").then(({ state }) => JSON.stringify(state()))`).then(JSON.parse)
process.on('uncaughtException', (error) => { log(String(error)); try { shot('error') } catch {} process.exit(1) })
const nextTo = (text) => until(`"${text}" in the notifications`, () => find(text), 20)

log("installing")
adb("reverse", "tcp:3000", "tcp:3000")
adb("install", "-r", "app.apk")
for (const permission of [ "RECORD_AUDIO", "POST_NOTIFICATIONS" ]) shell("pm", "grant", APP, `android.permission.${permission}`)
shell("settings", "put", "system", "show_touches", "1")
shell("cmd", "statusbar", "collapse")
shell("am", "start", "-W", "-n", `${APP}/io.dupuis.joffre.MainActivity`)
await sleep(8000)
await connect()
log(await evaluate("navigator.userAgent"))
await until("home", () => evaluate("document.readyState === 'complete'"))
await evaluate("location.href = '/session/password'")
await sleep(5000); socket.close(); await connect()
await until("password page", () => evaluate("Boolean(document.querySelector('[name=password]'))"))
await evaluate("document.querySelector('[name=email_address]').value = 'julie@example.com'; document.querySelector('[name=password]').value = 'password'; document.querySelector('[name=password]').form.requestSubmit()")
await until("signed in", () => evaluate("!location.pathname.startsWith('/session')"))
await evaluate(`Turbo.visit('/games/${game}')`)
const hide = "document.head.insertAdjacentHTML('beforeend', '<style>[class*=dev-signout], .branch-indicator, .feedback-corner { display: none !important }</style>')"
await until("table", () => evaluate("Boolean(document.querySelector('.call-button:not([hidden]):not([disabled])'))"))
await evaluate(hide)
await sleep(4000)
for (const key of shell("cmd", "notification", "list").split("\n").map((line) => line.trim()).filter((line) => line.includes("|android|"))) try { shell(`cmd notification snooze --for 1800000 '${key}'`) } catch (error) { log(String(error).slice(0, 200)) }
await sleep(4000)
shot("table")

began = Date.now()
const mark = (name) => { marks[name] = (Date.now() - began) / 1000; log("mark", name, marks[name]) }
const recorder = spawn("adb", [ "shell", "screenrecord", "--bit-rate", "8000000", "--time-limit", "120", "/sdcard/call.mp4" ])
await sleep(4000)
mark("call")
await tapPage(".call-button")
await until("in the call", async () => (await people()).inCall)
await until("friend joined", async () => (await people()).people.length > 0)
mark("joined")
await sleep(4500)
shot("in-call")
log(JSON.stringify(await people()))
mark("home")
shell("input", "keyevent", "KEYCODE_HOME")
await sleep(3000)
mark("shade")
shell("cmd", "statusbar", "expand-notifications")
await sleep(1500)
await nextTo("Hang up")
await sleep(3500)
shot("shade")
log("while away", JSON.stringify(await people()), shell("dumpsys", "audio").match(/recording activity[\s\S]{0,600}/i)?.[0])
log(shell("dumpsys", "activity", "services", APP).match(/isForeground=.*|foregroundServiceType.*/g)?.join(" | "))
let button = find("Hang up")
mark("hangup")
tap(button.x, button.y)
await until("hung up", async () => !(await people()).inCall, 20)
await sleep(3000)
shot("after")
mark("back")
shell("cmd", "statusbar", "collapse")
await sleep(1000)
shell("am", "start", "-n", `${APP}/io.dupuis.joffre.MainActivity`)
await sleep(7000)
shot("back")
await sleep(1500)
mark("end")
shell("pkill", "-INT", "screenrecord")
await new Promise((resolve) => { recorder.on("exit", resolve); setTimeout(resolve, 8000) })
await sleep(2000)
adb("pull", "/sdcard/call.mp4", "out/call.mp4")
writeFileSync("out/marks.json", JSON.stringify({ marks, taps }))

log("the question")
await tapPage(".call-button")
await until("in the call again", async () => (await people()).inCall)
await until("friend there", async () => (await people()).people.length > 0)
await sleep(3000)
log("asks:", await evaluate("window.joffreCall.asks"))
for (let tries = 0; tries < 5 && !(await evaluate("document.hidden")); tries++) {
  shell("input", "keyevent", "KEYCODE_HOME")
  await sleep(6000)
}
log("hidden:", await evaluate("document.hidden"))
const skip = (seconds) => evaluate(`(() => { const clock = performance.now.bind(performance); performance.now = () => clock() + ${seconds * 1000} })()`)
await skip(310)
await until("asked", async () => (await people()).question === "away", 20)
await sleep(1200)
shot("question-heads-up")
shell("cmd", "statusbar", "expand-notifications")
await nextTo("Stay on the call")
shot("question-shade")
button = find("Stay on the call")
tap(button.x, button.y)
await until("stayed", async () => { const { question, inCall } = await people(); return inCall && !question }, 20)
await sleep(1500)
shot("question-answered")
await skip(1810)
await until("asked again after half an hour", async () => (await people()).question === "away", 20)
await skip(61)
await until("hung up without an answer", async () => !(await people()).inCall, 20)
await sleep(1500)
shot("hung-up")
log("done")
process.exit(0)
