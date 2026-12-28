self.addEventListener("install", () => self.skipWaiting())

self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()))

self.addEventListener("push", (event) => {
  if (!event.data) return

  const { title, options } = event.data.json()
  event.waitUntil(self.registration.showNotification(title, options))
})

function visit(client, path) {
  return new Promise((resolve) => {
    const { port1, port2 } = new MessageChannel()
    port1.onmessage = () => resolve(true)
    setTimeout(resolve, 1000, false)
    client.postMessage({ visit: path }, [ port2 ])
  })
}

self.addEventListener("message", (event) => {
  if (event.data?.callOver) event.waitUntil(closeCallAlert())
})

async function closeCallAlert() {
  const alerts = await self.registration.getNotifications({ tag: "call" })
  alerts.forEach((alert) => alert.close())
}

async function tellPages(message) {
  const windows = await self.clients.matchAll({ type: "window" })
  windows.forEach((client) => client.postMessage(message))
}

self.addEventListener("notificationclick", (event) => {
  event.notification.close()
  if (event.action === "hang-up") return event.waitUntil(tellPages({ hangUp: true }))
  if (event.action === "stay") return event.waitUntil(tellPages({ stay: true }))

  const path = event.notification.data?.path || "/"

  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window" })
    const existing = windows.find((client) => new URL(client.url).pathname === path)
    if (existing) return existing.focus()

    const other = windows.find((client) => "navigate" in client)
    if (other) {
      try {
        const focused = await other.focus()
        if (await visit(focused, path)) return

        const navigated = await other.navigate(path)
        return (navigated || other).focus()
      } catch {}
    }

    return self.clients.openWindow(path)
  })())
})
