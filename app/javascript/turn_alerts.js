const KEY = "joffre-turn-alerts"

let turningOn = null
let saved = null
let saving = null
let gaveUp = false

export function change() {
  return turningOn
}

export async function check() {
  if (inApp()) return checkApp()
  if (!supported()) return "unsupported"

  const { permission, subscription } = await browserState()
  if (permission === "denied") return "denied"
  return subscription ? result(await save(subscription)) : "off"
}

export function turnOn() {
  if (!turningOn) {
    remember("on")
    turningOn = (inApp() ? turnOnInApp() : turnOnInBrowser())
      .catch((error) => {
        console.error(error)
        return "failed"
      })
      .finally(() => { turningOn = null })
    window.dispatchEvent(new Event("joffre:alerts"))
  }
  return turningOn
}

export async function turnOff() {
  remember("off")
  try {
    await saving?.done.catch(() => false)
    if (await (inApp() ? turnOffInApp() : turnOffInBrowser())) return "off"
  } catch (error) {
    console.error(error)
  }
  remember("on")
  return "on"
}

export async function startOn() {
  if (turningOn || remembered() === "off") return

  const { permission, subscription } = inApp() ? await askApp("state") : await browserState()
  if (turningOn || remembered() === "off") return
  if (permission === "granted" && subscription) return saveOnce(subscription)

  const choice = remembered()
  const wanted = choice === "on" ? permission === "granted" : inApp() && !choice && permission !== "denied"
  if (!wanted || gaveUp) return

  gaveUp = await turnOn() === "failed"
  if (gaveUp && !inApp()) remember("failed")
}

export function askWhilePlaying() {
  if (!inApp() && supported() && Notification.permission === "default" && !remembered()) turnOn()
}

function canOpenSettings() {
  return Boolean(window.joffreAlerts?.openSettings)
}

export async function allowed() {
  return (await askApp("state")).permission === "granted"
}

export function openSettings() {
  remember("on")
  window.joffreAlerts.openSettings()
}

export function inApp() {
  return Boolean(window.joffreAlerts)
}

function supported() {
  return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window
}

async function browserState() {
  if (!supported()) return {}

  const permission = Notification.permission
  const subscription = permission === "granted" && await currentSubscription()
  return { permission, subscription: subscription && fields(subscription) }
}

function settings() {
  const { turnAlertsPublicKeyValue, turnAlertsUrlValue, turnAlertsSessionValue } = document.querySelector("[data-controller='turn-alerts']").dataset
  return { publicKey: turnAlertsPublicKeyValue, url: turnAlertsUrlValue, session: turnAlertsSessionValue }
}

function askApp(action) {
  return window.joffreAlerts.ask(action, settings().publicKey)
}

async function checkApp() {
  try {
    const { permission, subscription } = await askApp("state")
    if (permission === "granted") return subscription ? result(await save(subscription)) : "off"

    if (subscription && !turningOn) await forget(subscription)
    return blocked(permission)
  } catch (error) {
    console.error(error)
    return "failed"
  }
}

async function turnOnInApp() {
  const { permission, subscription } = await askApp("enable")
  window.problems?.happened?.(`app notifications ${permission}`)
  if (permission !== "granted") return blocked(permission)
  return result(subscription && await save(subscription))
}

async function turnOnInBrowser() {
  if (!supported()) return "unsupported"

  const permission = await Notification.requestPermission()
  window.problems?.happened?.(`notifications ${permission}`)
  if (permission !== "granted") return permission === "denied" ? "denied" : "off"

  await navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
  const registration = await navigator.serviceWorker.ready
  const subscription = await registration.pushManager.getSubscription() ||
    await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: applicationServerKey() })
  return result(await save(fields(subscription)))
}

async function turnOffInApp() {
  const { subscription } = await askApp("state")
  if (subscription && !(await forget(subscription)).ok) return false

  await askApp("disable")
  return true
}

async function turnOffInBrowser() {
  const subscription = await currentSubscription()
  if (subscription && !(await forget(subscription)).ok) return false

  await subscription?.unsubscribe()
  return true
}

function blocked(permission) {
  if (permission !== "denied") return "off"
  return canOpenSettings() ? "blocked" : "denied"
}

function result(ok) {
  return ok ? "on" : "failed"
}

async function currentSubscription() {
  const registration = await navigator.serviceWorker.getRegistration("/")
  return registration?.pushManager.getSubscription()
}

function fields(subscription) {
  const { endpoint, keys } = subscription.toJSON()
  return { endpoint, p256dh_key: keys.p256dh, auth_key: keys.auth }
}

async function saveOnce(subscription) {
  if (saved !== stamp(subscription)) await save(subscription)
}

function save(subscription) {
  const mine = stamp(subscription)
  if (saving?.mine !== mine) {
    const current = { mine }
    current.done = send(subscription, mine).finally(() => { if (saving === current) saving = null })
    saving = current
  }
  return saving.done
}

async function send(subscription, mine) {
  const response = await request("POST", subscription)
  if (response.ok) {
    saved = mine
    if (remembered() !== "off") remember("on")
  }
  return response.ok
}

function stamp(subscription) {
  return `${settings().session} ${subscription.endpoint}`
}

function forget(subscription) {
  saved = null
  return request("DELETE", { endpoint: subscription.endpoint })
}

function request(method, subscription) {
  return fetch(settings().url, {
    method,
    headers: {
      "Content-Type": "application/json",
      "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
    },
    body: JSON.stringify({ push_subscription: subscription })
  })
}

function applicationServerKey() {
  const base64 = settings().publicKey.replace(/-/g, "+").replace(/_/g, "/")
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4)
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0))
}

function remembered() {
  try {
    return localStorage.getItem(KEY)
  } catch {
    return "off"
  }
}

function remember(choice) {
  try {
    localStorage.setItem(KEY, choice)
  } catch {
    return
  }
}
