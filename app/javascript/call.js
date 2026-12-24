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
const VOICE = { audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }

const tab = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2)}`
const people = new Map()
const early = new Map()
let room = null
let onScreen = null
let joinsNext = false
let microphone = null
let iceServers = null
let muted = false
let joinedAt = 0
let joining = false
let problem = null
let timers = []
let leavingTimer = null

export const supported = Boolean(window.RTCPeerConnection && navigator.mediaDevices?.getUserMedia)

export function state(game = room?.game) {
  if (room?.game !== game) return { inCall: false, joining, muted: false, problem, people: [] }

  return { inCall: Boolean(microphone), joining, muted, problem, people: others().map(({ player, name, muted, talking, link }) => ({ player, name, muted, talking, connected: link?.pc.connectionState === "connected" })) }
}

export function elsewhere() {
  return microphone && onScreen?.game !== room.game ? room : null
}

function others() {
  return [ ...people.values() ].filter(({ user }) => user !== room?.user)
}

export function watch(table) {
  clearTimeout(leavingTimer)
  onScreen = room?.game === table.game ? Object.assign(room, table) : table
  settle()
  if (joinsNext) join()
  joinsNext = false
  changed()
  return onScreen
}

export function stopWatching(table) {
  if (onScreen !== table) return

  onScreen = null
  clearTimeout(leavingTimer)
  leavingTimer = setTimeout(() => {
    settle()
    changed()
  }, LEFT_BEHIND)
  changed()
}

function enter(mine) {
  room = mine
  mine.id = `${mine.user}.${tab}`
  mine.subscribing = cable.subscribeTo({ channel: "CallChannel", game_id: mine.game, tab }, {
    connected: () => room === mine && reconnected(),
    received: (message) => room === mine && receive(message)
  })
  mine.subscribing.then((subscription) => {
    mine.subscription = subscription
    if (room === mine) reconnected()
  })
  timers.push(setInterval(forgetTheGone, HEARTBEAT))
}

export async function join() {
  if (joining || !onScreen) return
  if (room !== onScreen) leave()
  if (microphone) return

  const mine = room
  joining = true
  problem = null
  changed()
  const asking = navigator.mediaDevices.getUserMedia(VOICE)
  try {
    const [ stream, call ] = await Promise.all([ asking, fetchCall(mine.url) ])
    if (room !== mine) return silence(stream)

    iceServers = call.ice_servers
    joinedAt = call.now
    muted = false
    use(stream)
    soundSession("play-and-record")
    timers.push(setInterval(() => announce(), HEARTBEAT), setInterval(listen, LISTEN_EVERY))
    announce()
    signal("ask")
  } catch (error) {
    asking.then(silence, () => {})
    problem = [ "NotAllowedError", "SecurityError" ].includes(error.name) ? "refused" : "failed"
  } finally {
    joining = false
    settle()
    changed()
  }
}

export function joinNext() {
  joinsNext = true
}

export function leave() {
  if (!microphone) return

  signal("leave")
  hangUp()
  settle()
  changed()
}

export function toggleMute() {
  if (!microphone) return

  muted = !muted
  microphone.getAudioTracks().forEach((track) => { track.enabled = !muted })
  announce()
  changed()
}

function settle() {
  if (microphone || joining || room === onScreen) return

  if (room) unwatch()
  if (onScreen) enter(onScreen)
}

function unwatch() {
  timers.forEach(clearInterval)
  timers = []
  room.subscribing.then((subscription) => subscription.unsubscribe())
  room = null
  people.clear()
  early.clear()
}

function hangUp() {
  if (microphone) silence(microphone)
  microphone = null
  people.forEach(unlink)
  timers.splice(1).forEach(clearInterval)
  soundSession("ambient")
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

async function takeMicrophoneBack() {
  if (!microphone || document.hidden || microphone.getAudioTracks().some((track) => track.readyState === "live")) return

  const lost = microphone
  try {
    const stream = await navigator.mediaDevices.getUserMedia(VOICE)
    if (microphone !== lost) return silence(stream)

    use(stream)
    const [ track ] = stream.getAudioTracks()
    people.forEach(({ link }) => link?.pc.getSenders().forEach((sender) => sender.replaceTrack(track)))
  } catch {
    problem = "failed"
    leave()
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

function signal(kind, details = {}) {
  room?.subscription?.perform("signal", { kind, ...details })
}

function announce() {
  if (microphone) signal("here", { muted, joined: joinedAt })
}

function reconnected() {
  signal("ask")
  announce()
}

function receive(message) {
  if (message.from === room.id) return

  const { kind, from } = message
  if (kind === "ask") return announce()
  if (kind === "leave") return forget(from)
  if (kind === "away") return people.get(from)?.link?.pc.connectionState !== "connected" && forget(from)
  if (kind === "removed") return remove(message.user)
  if (kind === "here") return meet(message)
  if (!microphone) return

  if (kind === "hello") callUp(message)
  else if (kind === "offer") answer(message)
  else if (kind === "answer") accept(message)
  else if (kind === "candidate") addCandidate(message)
}

function meet(message) {
  const { from, player, user, name } = message
  if (user === room.user) return microphone && message.joined > joinedAt && leave()

  const person = people.get(from) || { id: from }
  people.set(from, Object.assign(person, { player, user, name, muted: Boolean(message.muted), seenAt: Date.now() }))
  askForCall(person)
  changed()
}

function remove(user) {
  if (user === room.user) leave()
  people.forEach((person) => person.user === user && forget(person.id))
}

function askForCall(person) {
  if (!microphone || (person.link && !isStuck(person.link)) || room.id > person.id || Date.now() - (person.askedAt || 0) < ASK_AGAIN_AFTER) return

  person.askedAt = Date.now()
  signal("hello", { to: person.id })
}

function isStuck({ pc, madeAt }) {
  return pc.connectionState !== "connected" && Date.now() - madeAt > CONNECTS_WITHIN
}

function callUp({ from, player, user, name }) {
  const person = people.get(from) || { id: from, player, user, name, seenAt: Date.now() }
  people.set(from, person)
  makeLink(person, crypto.randomUUID?.() || `${Date.now()}-${Math.random()}`)
  offer(person)
}

async function offer(person, options) {
  const { link } = person
  try {
    await link.pc.setLocalDescription(await link.pc.createOffer(options))
    if (person.link === link) signal("offer", { to: person.id, link: link.id, description: link.pc.localDescription })
  } catch (error) {
    if (person.link === link) unlink(person)
  }
}

async function answer({ from, player, user, name, link: id, description }) {
  const person = people.get(from) || { id: from, player, user, name, seenAt: Date.now() }
  people.set(from, person)
  if (person.link?.id !== id) makeLink(person, id)

  const { link } = person
  try {
    await link.pc.setRemoteDescription(description)
    await link.pc.setLocalDescription(await link.pc.createAnswer())
    signal("answer", { to: from, link: id, description: link.pc.localDescription })
    await addWaitingCandidates(link)
  } catch {
    if (person.link === link) unlink(person)
  }
}

async function accept({ from, link: id, description }) {
  const link = people.get(from)?.link
  if (link?.id !== id || link.pc.signalingState !== "have-local-offer") return

  try {
    await link.pc.setRemoteDescription(description)
    await addWaitingCandidates(link)
  } catch {
    unlink(people.get(from))
  }
}

async function addCandidate({ from, link: id, candidate }) {
  const link = people.get(from)?.link
  if (link?.id !== id) return keepForLater(id, candidate)
  if (!link.pc.remoteDescription) return link.waiting.push(candidate)

  await link.pc.addIceCandidate(candidate).catch(() => {})
}

function keepForLater(id, candidate) {
  if (early.size >= MOST_EARLY) early.clear()
  early.set(id, [ ...(early.get(id) || []), candidate ])
}

async function addWaitingCandidates(link) {
  await Promise.all(link.waiting.splice(0).map((candidate) => link.pc.addIceCandidate(candidate).catch(() => {})))
}

function makeLink(person, id) {
  unlink(person)
  const pc = new RTCPeerConnection({ iceServers })
  const link = person.link = { id, pc, madeAt: Date.now(), waiting: early.get(id) || [], audio: new Audio() }
  early.delete(id)
  link.audio.autoplay = true
  link.audio.playsInline = true
  microphone.getTracks().forEach((track) => pc.addTrack(track, microphone))

  pc.addEventListener("icecandidate", ({ candidate }) => candidate && person.link === link && signal("candidate", { to: person.id, link: id, candidate }))
  pc.addEventListener("track", ({ track, streams }) => {
    link.audio.srcObject = streams[0] || new MediaStream([ track ])
    link.audio.play().catch(() => {})
  })
  pc.addEventListener("connectionstatechange", () => {
    if (person.link !== link) return
    if (pc.connectionState === "failed") {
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

function forget(id) {
  const person = people.get(id)
  if (!person) return

  unlink(person)
  people.delete(id)
  changed()
}

function forgetTheGone() {
  people.forEach((person) => {
    if (Date.now() - person.seenAt > GONE_AFTER) forget(person.id)
  })
}

function listen() {
  let different = false
  people.forEach((person) => {
    const receiver = person.link?.pc.getReceivers()[0]
    const level = receiver?.getSynchronizationSources?.()[0]?.audioLevel || 0
    if (level > TALKING && !person.muted) person.talkedAt = Date.now()
    const talking = Date.now() - (person.talkedAt || 0) < KEEPS_TALKING
    if (talking !== Boolean(person.talking)) different = true
    person.talking = talking
  })
  if (different) changed()
}

function changed() {
  document.dispatchEvent(new CustomEvent("call:change"))
}

document.addEventListener("visibilitychange", () => {
  takeMicrophoneBack()
  if (!document.hidden && microphone) people.forEach(({ link }) => link?.audio.play().catch(() => {}))
})
document.addEventListener("turbo:render", () => document.getElementById("call-bar") || leave())
window.addEventListener("pagehide", (event) => !event.persisted && leave())
