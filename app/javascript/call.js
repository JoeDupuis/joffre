import { cable } from "@hotwired/turbo-rails"

const HEARTBEAT = 8000
const GONE_AFTER = 40000
const ASK_AGAIN_AFTER = 5000
const LISTEN_EVERY = 200
const TALKING = 0.02
const KEEPS_TALKING = 400
const CONNECTS_WITHIN = 15000
const MOST_EARLY = 100
const LEFT_BEHIND = 3000
const REQUEST_TIMEOUT = 10000
const START_WITHIN = 60000
const CHECK_EVERY = 1000
const LISTEN_TO_SELF_EVERY = 5000
const ALONE_AFTER_OTHERS = 60000
const ALONE_FROM_THE_START = 600000
const QUIET = 600000
const GAME_OVER = 600000
const UNTOUCHED = 1800000
const UNTOUCHED_WHILE_TALKING = 7200000
const JUST_TALKED = 120000
const AWAY = 300000
const STILL_AWAY = 1800000
const ANSWER_WITHIN = 60000
const RING_AGAIN_AFTER = 30000
const START_KEY = "joffre:start-call"
const VOICE = { audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }

const tab = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`
const rooms = new Map()
let onScreen = null
let shown = null
let lingering = null
let leavingTimer = null
let attempt = null
let call = null
let lost = null
let microphone = null
let iceServers = null
let muted = false
let silenced = new Set()
let joinedAt = 0
let timers = []
let question = null
let clock = null
let reachable = () => false

export const supported = Boolean(window.RTCPeerConnection && navigator.mediaDevices?.getUserMedia)

export function state(room = call) {
  return {
    inCall: Boolean(call && call === room),
    joining: Boolean(attempt && attempt.room === room),
    muted,
    question: call && call === room ? question : null,
    rings: question && call === room ? clock.rings : 0,
    people: room?.people ? others(room).map(({ player, name, muted, talking, link }) => ({ player, name, muted, talking, silenced: Boolean(link?.audio.muted), connected: link?.pc.connectionState === "connected" })) : []
  }
}

export function bar() {
  if (call) return { room: call, away: call !== onScreen && !onScreen?.problem, inCall: true, problem: onScreen?.problem }
  if (onScreen?.problem) return { room: onScreen, problem: onScreen.problem }
  if (lost) return { room: lost, away: true, problem: lost.problem }
  if (onScreen && !onScreen.lobby && !onScreen.brushedOff && others(onScreen).length > 0) return { room: onScreen }
}

function others({ people, user }) {
  return [ ...people.values() ].filter((person) => person.user !== user)
}

export function watch(table) {
  if (rooms.has(table.game) && rooms.get(table.game).user !== table.user) close(rooms.get(table.game))
  const room = rooms.get(table.game) || open(table)
  Object.assign(room, table)
  shown = table
  onScreen = room
  if (room === call) attempt = null
  if (lost?.game === room.game) lost = null
  tidy()
  if (wasAskedToStart(room)) join()
  changed()
  return room
}

export function stopWatching(table) {
  if (shown !== table) return

  lingering = onScreen
  shown = onScreen = null
  clearTimeout(leavingTimer)
  leavingTimer = setTimeout(() => {
    lingering = null
    tidy()
  }, LEFT_BEHIND)
  changed()
}

function open({ game, user }) {
  const room = { game, user, id: `${user}.${tab}`, people: new Map(), early: new Map(), problem: null, brushedOff: false }
  rooms.set(game, room)
  room.subscribing = cable.subscribeTo({ channel: "CallChannel", game_id: game, tab }, {
    connected: () => rooms.get(game) === room && reconnected(room),
    received: (message) => rooms.get(game) === room && receive(room, message),
    rejected: () => rooms.get(game) === room && lose(room)
  })
  room.subscribing.then((subscription) => {
    room.subscription = subscription
  })
  room.timer = setInterval(() => forgetTheGone(room), HEARTBEAT)
  return room
}

function close(room) {
  clearInterval(room.timer)
  rooms.delete(room.game)
  room.subscribing.then((subscription) => subscription.unsubscribe())
}

function tidy() {
  rooms.forEach((room) => {
    if (![ onScreen, lingering, call, attempt?.room ].includes(room)) close(room)
  })
}

export function startAt(page) {
  try {
    sessionStorage.setItem(START_KEY, JSON.stringify({ page, at: Date.now() }))
  } catch {}
}

function wasAskedToStart({ page }) {
  try {
    const asked = JSON.parse(sessionStorage.getItem(START_KEY))
    if (asked?.page !== page) return false

    sessionStorage.removeItem(START_KEY)
    return Date.now() - asked.at < START_WITHIN
  } catch {
    return false
  }
}

export async function join() {
  const room = onScreen
  if (!room || call === room || attempt?.room === room) return

  const mine = attempt = { room }
  room.problem = null
  lost = null
  changed()
  const borrowed = microphone
  const asking = borrowed ? Promise.resolve(borrowed) : askForMicrophone()
  const giveBack = (stream) => stream !== microphone && silence(stream)
  asking.then((stream) => attempt !== mine && giveBack(stream), () => {})
  try {
    let [ stream, details ] = await Promise.all([ asking, fetchCall(room.url) ])
    if (borrowed && !microphone && attempt === mine) stream = await askForMicrophone()
    if (attempt !== mine) return giveBack(stream)

    if (call) endCall()
    call = room
    iceServers = details.ice_servers
    joinedAt = details.now
    question = null
    clock = { alone: performance.now(), met: others(room).length > 0, voice: performance.now(), touch: performance.now(), over: null, energy: null, away: document.hidden ? performance.now() + AWAY : null }
    if (!microphone) {
      muted = false
      use(stream)
    }
    window.problems?.happened?.("call joined")
    timers = [ setInterval(announce, HEARTBEAT), setInterval(listen, LISTEN_EVERY), setInterval(checkUp, CHECK_EVERY), setInterval(listenToSelf, LISTEN_TO_SELF_EVERY) ]
    announce()
    signal(room, "ask")
  } catch (error) {
    asking.then(giveBack, () => {})
    if (attempt === mine) fail(room, [ "NotAllowedError", "SecurityError" ].includes(error.name) ? "refused" : "failed", error)
  } finally {
    if (attempt === mine) attempt = null
    if (!microphone && !attempt) soundSession("ambient")
    tidy()
    changed()
  }
}

export function leave() {
  attempt = null
  if (call) hangUp()
}

export function dismiss() {
  lost = null
  if (onScreen?.problem) onScreen.problem = null
  else if (onScreen) onScreen.brushedOff = true
  changed()
}

export function stay() {
  if (!call || !question) return

  if (question === "over") clock.over = Infinity
  clock.voice = clock.touch = performance.now()
  if (document.hidden) clock.away = performance.now() + STILL_AWAY
  question = null
  changed()
}

export function canReach(check) {
  reachable = check
}

export function toggleMute() {
  if (!call) return

  muted = !muted
  microphone.getAudioTracks().forEach((track) => { track.enabled = !muted })
  announce()
  changed()
}

export function hush(users) {
  silenced = new Set(users)
  rooms.forEach((room) => room.people.forEach(quieten))
}

function quieten({ user, link }) {
  if (link) link.audio.muted = silenced.has(user)
}

function leaveEverything() {
  attempt = lingering = lost = null
  if (call) hangUp()
  else tidy()
}

function fail(room, problem, error) {
  if (problem === "refused") window.problems?.happened?.("microphone refused", { error })
  else window.problems?.report("Call failed", { message: `${problem}: ${error}` })
  explain(room, problem)
}

function explain(room, problem) {
  room.problem = problem
  if (room !== onScreen) lost = { game: room.game, name: room.name, page: room.page, problem }
}

function lose(room) {
  if (attempt?.room === room) attempt = null
  if (call === room) hangUp()
  else changed()
}

function hangUp() {
  window.problems?.happened?.("call ended")
  endCall()
  const stream = microphone
  microphone = null
  silence(stream)
  if (!attempt) soundSession("ambient")
  tidy()
  changed()
}

function endCall() {
  signal(call, "leave")
  timers.forEach(clearInterval)
  call.people.forEach(unlink)
  call.early.clear()
  call = question = clock = null
}

function silence(stream) {
  stream.getTracks().forEach((track) => track.stop())
}

function use(stream) {
  microphone = stream
  stream.getAudioTracks().forEach((track) => {
    track.enabled = !muted
    track.addEventListener("ended", () => microphone === stream && takeMicrophoneBack())
  })
}

function askForMicrophone() {
  soundSession("play-and-record")
  return navigator.mediaDevices.getUserMedia(VOICE)
}

async function takeMicrophoneBack() {
  if (!microphone || document.hidden || microphone.getAudioTracks().some((track) => track.readyState === "live")) return

  const silent = microphone
  try {
    const stream = await askForMicrophone()
    if (microphone !== silent) return silence(stream)

    use(stream)
    const [ track ] = stream.getAudioTracks()
    call.people.forEach(({ link }) => link?.pc.getSenders().forEach((sender) => sender.replaceTrack(track)))
  } catch (error) {
    if (microphone !== silent) return
    fail(call, "lost", error)
    hangUp()
  }
}

async function fetchCall(url) {
  const response = await fetch(url, { headers: { Accept: "application/json" }, cache: "no-store", signal: AbortSignal.timeout(REQUEST_TIMEOUT) })
  if (!response.ok || response.redirected) throw new Error(`Call request failed with ${response.status}`)

  return response.json()
}

function soundSession(type) {
  if (navigator.audioSession) navigator.audioSession.type = type
}

function signal(room, kind, details = {}) {
  room.subscription?.perform("signal", { kind, ...details })
}

function announce() {
  signal(call, "here", { muted, joined: joinedAt })
}

function reconnected(room) {
  signal(room, "ask")
  if (call === room) announce()
}

function receive(room, message) {
  if (message.from === room.id) return

  const { kind, from } = message
  if (kind === "silenced") return hush(message.users)
  if (kind === "ask") return call === room && announce()
  if (kind === "leave") return forget(room, from)
  if (kind === "away") return room.people.get(from)?.link?.pc.connectionState !== "connected" && forget(room, from)
  if (kind === "removed") return remove(room, message.user)
  if (kind === "here") return meet(room, message)
  if (call !== room) return

  if (kind === "hello") callUp(message)
  else if (kind === "offer") answer(message)
  else if (kind === "answer") accept(message)
  else if (kind === "candidate") addCandidate(message)
}

function meet(room, message) {
  const { from, player, user, name } = message
  if (user === room.user) return call === room && message.joined > joinedAt && hangUp()

  const person = room.people.get(from) || { id: from }
  room.people.set(from, Object.assign(person, { player, user, name, muted: Boolean(message.muted), seenAt: Date.now() }))
  if (call === room) {
    clock.met = true
    askForCall(person)
  }
  changed()
}

function remove(room, user) {
  if (user === room.user) lose(room)
  room.people.forEach((person) => person.user === user && forget(room, person.id))
}

function askForCall(person) {
  if ((person.link && !isStuck(person.link)) || call.id > person.id || Date.now() - (person.askedAt || 0) < ASK_AGAIN_AFTER) return

  if (person.link && !person.link.worked) window.problems?.report("Call did not connect", { message: `Still ${person.link.pc.connectionState}`, steadily: true })
  person.askedAt = Date.now()
  signal(call, "hello", { to: person.id })
}

function isStuck({ pc, madeAt }) {
  return pc.connectionState !== "connected" && Date.now() - madeAt > CONNECTS_WITHIN
}

function callUp({ from, player, user, name }) {
  const person = call.people.get(from) || { id: from, player, user, name, seenAt: Date.now() }
  call.people.set(from, person)
  makeLink(person, crypto.randomUUID?.() || `${Date.now()}-${Math.random()}`)
  offer(person)
}

async function offer(person, options) {
  const { link } = person
  try {
    await link.pc.setLocalDescription(await link.pc.createOffer(options))
    if (person.link === link) signal(call, "offer", { to: person.id, link: link.id, description: link.pc.localDescription })
  } catch (error) {
    window.problems?.happened?.("voice setup failed", { error })
    if (person.link === link) unlink(person)
  }
}

async function answer({ from, player, user, name, link: id, description }) {
  const person = call.people.get(from) || { id: from, player, user, name, seenAt: Date.now() }
  call.people.set(from, person)
  if (person.link?.id !== id) makeLink(person, id)

  const { link } = person
  try {
    await link.pc.setRemoteDescription(description)
    await link.pc.setLocalDescription(await link.pc.createAnswer())
    if (person.link !== link) return

    signal(call, "answer", { to: from, link: id, description: link.pc.localDescription })
    await addWaitingCandidates(link)
  } catch (error) {
    window.problems?.happened?.("voice setup failed", { error })
    if (person.link === link) unlink(person)
  }
}

async function accept({ from, link: id, description }) {
  const person = call.people.get(from)
  const link = person?.link
  if (link?.id !== id || link.pc.signalingState !== "have-local-offer") return

  try {
    await link.pc.setRemoteDescription(description)
    await addWaitingCandidates(link)
  } catch (error) {
    window.problems?.happened?.("voice setup failed", { error })
    if (person.link === link) unlink(person)
  }
}

async function addCandidate({ from, link: id, candidate }) {
  const link = call.people.get(from)?.link
  if (link?.id !== id) return keepForLater(id, candidate)
  if (!link.pc.remoteDescription) return link.waiting.push(candidate)

  await link.pc.addIceCandidate(candidate).catch(() => {})
}

function keepForLater(id, candidate) {
  if (call.early.size >= MOST_EARLY) call.early.clear()
  call.early.set(id, [ ...(call.early.get(id) || []), candidate ])
}

async function addWaitingCandidates(link) {
  await Promise.all(link.waiting.splice(0).map((candidate) => link.pc.addIceCandidate(candidate).catch(() => {})))
}

function makeLink(person, id) {
  unlink(person)
  const pc = new RTCPeerConnection({ iceServers })
  const link = person.link = { id, pc, madeAt: Date.now(), waiting: call.early.get(id) || [], audio: new Audio() }
  call.early.delete(id)
  link.audio.autoplay = true
  link.audio.playsInline = true
  quieten(person)
  microphone.getTracks().forEach((track) => pc.addTrack(track, microphone))

  pc.addEventListener("icecandidate", ({ candidate }) => candidate && person.link === link && signal(call, "candidate", { to: person.id, link: id, candidate }))
  pc.addEventListener("track", ({ track, streams }) => {
    link.audio.srcObject = streams[0] || new MediaStream([ track ])
    link.audio.play().catch((error) => error.name !== "AbortError" && window.problems?.happened?.("voice blocked", { error }))
  })
  pc.addEventListener("connectionstatechange", () => {
    if (person.link !== link) return
    if ([ "connected", "disconnected", "failed" ].includes(pc.connectionState)) window.problems?.happened?.(`voice ${pc.connectionState}`)
    if (pc.connectionState === "connected") link.worked = true
    if (pc.connectionState === "failed") {
      if (!link.worked) window.problems?.report("Call did not connect", { message: "The connection failed" })
      unlink(person)
      askForCall(person)
    }
    changed()
  })
}

function unlink(person) {
  const { link } = person
  if (!link) return

  person.link = null
  person.talking = false
  link.audio.srcObject = null
  link.pc.close()
}

function forget(room, id) {
  const person = room.people.get(id)
  if (!person) return

  unlink(person)
  room.people.delete(id)
  if (others(room).length === 0) room.brushedOff = false
  changed()
}

function forgetTheGone(room) {
  room.people.forEach((person) => {
    if (Date.now() - person.seenAt > GONE_AFTER) forget(room, person.id)
  })
}

function listen() {
  let different = false
  call.people.forEach((person) => {
    const receiver = person.link?.pc.getReceivers()[0]
    const level = receiver?.getSynchronizationSources?.()[0]?.audioLevel || 0
    if (level > TALKING && !person.muted && !silenced.has(person.user)) {
      person.talkedAt = Date.now()
      heardVoice()
    }
    const talking = Date.now() - (person.talkedAt || 0) < KEEPS_TALKING
    if (talking !== Boolean(person.talking)) different = true
    person.talking = talking
  })
  if (different) changed()
}

async function listenToSelf() {
  const mine = clock
  const link = [ ...call.people.values() ].map((person) => person.link).find((link) => link?.pc.connectionState === "connected")
  if (!link || muted) return

  const reports = await link.pc.getStats().catch(() => new Map())
  if (clock !== mine) return

  reports.forEach(({ type, kind, totalAudioEnergy: energy, totalSamplesDuration: duration }) => {
    if (type !== "media-source" || kind !== "audio" || !(duration > 0)) return

    const before = clock.energy
    clock.energy = { energy, duration }
    if (before && duration > before.duration && Math.sqrt((energy - before.energy) / (duration - before.duration)) > TALKING) heardVoice()
  })
}

function heardVoice() {
  clock.voice = performance.now()
  if (question !== "quiet") return

  question = null
  changed()
}

function checkUp() {
  const now = performance.now()
  if (others(call).length > 0) {
    clock.met = true
    clock.alone = now
  } else if (now - clock.alone > (clock.met ? ALONE_AFTER_OTHERS : ALONE_FROM_THE_START)) return endFor("nobody")

  if (question) return waitForAnswer(now)

  const over = Boolean(onScreen === call && call.over)
  if (over && clock.over === null) clock.over = now
  question = others(call).length > 0 && reasonToAsk(now, over)
  if (!question) return

  clock.asked = now
  clock.rings = 1
  changed()
}

function waitForAnswer(now) {
  if (now - clock.asked > ANSWER_WITHIN) return endFor("unanswered")
  if (clock.rings > 1 || now - clock.asked < RING_AGAIN_AFTER) return

  clock.rings += 1
  changed()
}

function reasonToAsk(now, over) {
  if (now - clock.voice > QUIET) return "quiet"
  if (clock.away && now > clock.away && reachable()) return "away"
  const talkingInTheBackground = document.hidden && now - clock.voice < JUST_TALKED
  if (over && !talkingInTheBackground && now - clock.over > GAME_OVER) return "over"
  if (now - clock.touch > (talkingInTheBackground ? UNTOUCHED_WHILE_TALKING : UNTOUCHED)) return "untouched"
  return null
}

function endFor(reason) {
  explain(call, reason)
  hangUp()
}

function touched() {
  if (clock) clock.touch = performance.now()
}

function movedAway() {
  if (!clock) return

  clock.away = document.hidden ? performance.now() + AWAY : null
  if (document.hidden || question !== "away") return

  question = null
  changed()
}

function changed() {
  document.dispatchEvent(new CustomEvent("call:change"))
}

document.addEventListener("pointerdown", touched, { capture: true, passive: true })
document.addEventListener("keydown", touched, { capture: true })
document.addEventListener("visibilitychange", () => {
  touched()
  movedAway()
  takeMicrophoneBack()
  if (!document.hidden && call) call.people.forEach(({ link }) => link?.audio.play().catch(() => {}))
})
document.addEventListener("turbo:render", () => document.getElementById("call-bar") || leaveEverything())
window.addEventListener("pagehide", (event) => !event.persisted && leaveEverything())
