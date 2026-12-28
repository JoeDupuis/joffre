(() => {
  if (window !== window.top) return

  const tell = (message) => window.joffreApp.postMessage(JSON.stringify(message))
  const show = (body) => {
    if (!body?.dataset.level) return

    const colors = getComputedStyle(document.documentElement)
    tell({
      kind: "screen",
      language: document.documentElement.lang,
      wall: colors.getPropertyValue("--wall").trim(),
      felt: colors.getPropertyValue("--table").trim(),
      mark: colors.getPropertyValue("--hi").trim(),
      path: window.location.pathname,
      tabs: Boolean(body.dataset.player) && Number(body.dataset.level) < 2 && !body.classList.contains("-immersive"),
      table: body.classList.contains("-immersive")
    })
  }

  const questions = new Map()
  const waiting = new Map()
  let asked = 0

  window.joffreApp.addEventListener("message", ({ data }) => {
    const { id, permission, subscription } = JSON.parse(data)
    questions.get(id)?.({ permission, subscription })
    questions.delete(id)
  })
  window.joffreAlerts = {
    ask: (action, key) => {
      if (!waiting.has(action)) {
        const answer = new Promise((resolve) => {
          asked += 1
          questions.set(asked, resolve)
          tell({ kind: "alerts", id: asked, action, key })
        })
        waiting.set(action, answer.finally(() => waiting.delete(action)))
      }
      return waiting.get(action)
    },
    seen: (tag) => tell({ kind: "seen", tag }),
    openSettings: () => tell({ kind: "alert settings" })
  }

  window.joffreCall = { show: (alert) => tell({ kind: "call", alert }) }

  Object.defineProperty(navigator, "canShare", { configurable: true, value: () => true })
  Object.defineProperty(navigator, "share", {
    configurable: true,
    value: async ({ title = "", text = "", url = "" }) => tell({ kind: "share", title, text, url })
  })

  document.addEventListener("turbo:before-render", ({ detail }) => show(detail.newBody))
  document.addEventListener("turbo:load", () => show(document.body))
  document.addEventListener("DOMContentLoaded", () => {
    const style = document.createElement("style")
    style.textContent = `
      body[data-player]:not([data-player=""]):is([data-level="0"], [data-level="1"]):not(.-immersive) { padding-bottom: 80px; }
      body[data-player]:not([data-player=""]) .masthead .links { display: none; }
    `
    document.head.append(style)
    show(document.body)
  })
})()
