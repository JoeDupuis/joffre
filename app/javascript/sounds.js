const FILES = {
  "card-1": RAILS_ASSET_URL("/card-1.wav"),
  "card-2": RAILS_ASSET_URL("/card-2.wav"),
  "card-3": RAILS_ASSET_URL("/card-3.wav"),
  "lift-1": RAILS_ASSET_URL("/lift-1.wav"),
  "lift-2": RAILS_ASSET_URL("/lift-2.wav"),
  "sweep": RAILS_ASSET_URL("/sweep.mp3"),
  "shuffle": RAILS_ASSET_URL("/shuffle.mp3"),
  "button": RAILS_ASSET_URL("/button.wav"),
  "bid": RAILS_ASSET_URL("/bid.wav"),
  "knock": RAILS_ASSET_URL("/knock.wav"),
  "win": RAILS_ASSET_URL("/win.mp3")
}

const SOUNDS = {
  card: { files: ["card-1", "card-2", "card-3"], volume: 0.8, vary: 0.05, buzz: 14 },
  lift: { files: ["lift-1", "lift-2"], volume: 0.35, vary: 0.06, buzz: 6 },
  refuse: { files: ["knock"], volume: 0.4, speed: 0.8, beats: [0, 0.09], buzz: [18, 50, 18] },
  sweep: { files: ["sweep"], volume: 0.4, vary: 0.04 },
  shuffle: { files: ["shuffle"], volume: 0.4, vary: 0.03 },
  button: { files: ["button"], volume: 0.45, vary: 0.03, buzz: 8 },
  bid: { files: ["bid"], volume: 0.5, vary: 0.03, buzz: 14 },
  pass: { files: ["knock"], volume: 0.5, vary: 0.03, buzz: 10 },
  message: { files: ["knock"], volume: 0.3, speed: 1.5, vary: 0.02, beats: [0, 0.13] },
  win: { files: ["win"], volume: 0.5 }
}

const BUTTONS = "button, summary, input[type=submit], input[type=checkbox], input[type=radio], .button, .link-button, .overlay-button, .text-button, .masthead .link, .settings-link"
const OWN_SOUND = ".hand .slot, .bid-button, .collect, [aria-disabled=true]"
const GESTURES = ["pointerup", "touchend", "click", "keydown"]
const KEY = "joffre:sounds"
const TOO_LATE = 300

const clips = {}
const lastFile = {}
let choice = null
let context = null

export function soundsOn() {
  try {
    choice = localStorage.getItem(KEY) || choice
  } catch {}
  return choice !== "off"
}

export function turnSounds(on) {
  choice = on ? "on" : "off"
  try {
    localStorage.setItem(KEY, choice)
  } catch {}
  if (on) {
    loadAll()
    wake()
  }
}

export async function play(name, { buzz = false } = {}) {
  if (!soundsOn() || document.hidden) return

  const sound = SOUNDS[name]
  if (buzz && sound.buzz && navigator.userActivation?.hasBeenActive) navigator.vibrate?.(sound.buzz)
  if (!context) return

  const askedAt = performance.now()
  if (context.state !== "running") await context.resume().catch(() => {})
  const clip = await load(pickFile(name, sound.files))
  if (!clip || context.state !== "running" || performance.now() - askedAt > TOO_LATE) return

  const beats = sound.beats || [0]
  beats.forEach((beat) => start(clip, sound, beat))
  document.dispatchEvent(new CustomEvent("sounds:play", { detail: { name } }))
}

function start(clip, { volume, vary = 0, speed = 1 }, beat) {
  const source = context.createBufferSource()
  const gain = context.createGain()
  source.buffer = clip
  source.playbackRate.value = speed * (1 + (Math.random() * 2 - 1) * vary)
  gain.gain.value = volume
  source.connect(gain).connect(context.destination)
  source.start(context.currentTime + beat)
}

function pickFile(name, files) {
  const others = files.filter((file) => files.length === 1 || file !== lastFile[name])
  return lastFile[name] = others[Math.floor(Math.random() * others.length)]
}

function load(file) {
  return clips[file] ||= fetchClip(FILES[file]).catch(() => { delete clips[file] })
}

function loadAll() {
  Object.keys(FILES).forEach(load)
}

async function fetchClip(url) {
  const response = await fetch(url)
  if (!response.ok) throw new Error(`Sound request failed with ${response.status}`)

  return new OfflineAudioContext(1, 1, 44100).decodeAudioData(await response.arrayBuffer())
}

function wake() {
  if (!soundsOn() || !window.AudioContext) return

  if (!context) {
    if (navigator.audioSession && navigator.audioSession.type !== "play-and-record") navigator.audioSession.type = "ambient"
    context = new AudioContext({ latencyHint: "interactive" })
  }
  if (context.state !== "running") context.resume().catch(() => {})
}

GESTURES.forEach((gesture) => document.addEventListener(gesture, wake, { capture: true, passive: true }))
document.addEventListener("touchstart", () => {}, { passive: true })

document.addEventListener("click", (event) => {
  const button = event.target.closest?.(BUTTONS)
  if (button && !button.matches(OWN_SOUND)) play("button", { buzz: true })
}, { capture: true })

if (soundsOn()) loadAll()
