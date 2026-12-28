import { canReach, leave, state, stay } from "call"

const TAG = "call"
let told = ""
let showing = false
let work = Promise.resolve()

function tell() {
  const { inCall, people, question, rings } = state()
  const words = document.getElementById("call-question")?.dataset
  const names = [ ...new Set(people.map(({ name }) => name)) ]
  const who = names.length > 0 ? words?.names.replace("NAMES", () => new Intl.ListFormat(document.documentElement.lang).format(names)) : words?.alone
  const alert = inCall && words ? { title: question ? words.question : words.title, body: question ? words.warning : who, hangUp: words.hangUp, stay: words.stay, question: Boolean(question), rings } : null
  const next = JSON.stringify([ alert, document.hidden ])
  if (next === told) return

  told = next
  window.joffreCall?.show(alert)
  if (!window.joffreCall) work = work.then(() => notify(document.hidden ? alert : null, next)).catch(() => {})
}

async function notify(alert, wanted) {
  if (!("Notification" in window) || !(Notification.maxActions > 0) || Notification.permission !== "granted") return

  const registration = await navigator.serviceWorker?.getRegistration("/")
  if (!registration || wanted !== told) return
  if (!alert && !showing) return
  if (!alert || !await registration.pushManager?.getSubscription()) return clear(registration)

  showing = true
  await registration.showNotification(alert.title, {
    body: alert.body,
    tag: TAG,
    icon: "/hat.png",
    silent: !alert.question,
    renotify: alert.question,
    requireInteraction: true,
    actions: [ ...(alert.question ? [ { action: "stay", title: alert.stay } ] : []), { action: "hang-up", title: alert.hangUp } ],
    data: { path: window.location.pathname }
  })
}

async function clear(registration) {
  showing = false
  const shown = await registration.getNotifications({ tag: TAG })
  shown.forEach((notification) => notification.close())
}

canReach(() => window.joffreCall ? Boolean(window.joffreCall.asks) : showing)
document.addEventListener("call:change", tell)
document.addEventListener("visibilitychange", tell)
window.addEventListener("pagehide", () => showing && navigator.serviceWorker?.controller?.postMessage({ callOver: true }))
window.addEventListener("joffre:hang-up", leave)
window.addEventListener("joffre:stay", stay)
navigator.serviceWorker?.addEventListener("message", ({ data }) => {
  if (data?.hangUp) leave()
  if (data?.stay) stay()
})
