(() => {
  const show = (body) => {
    if (!body?.dataset.level) return

    const colors = getComputedStyle(document.documentElement)
    window.webkit.messageHandlers.joffreApp.postMessage({
      language: document.documentElement.lang,
      wall: colors.getPropertyValue("--wall").trim(),
      felt: colors.getPropertyValue("--table").trim(),
      path: window.location.pathname,
      tabs: Boolean(body.dataset.player) && Number(body.dataset.level) < 2 && !body.classList.contains("-immersive"),
      table: body.classList.contains("-immersive")
    })
  }

  delete window.PublicKeyCredential

  const waiting = new Map()
  window.joffreAlerts = {
    ask: (action) => {
      if (!waiting.has(action)) {
        const answer = window.webkit.messageHandlers.joffreAlerts.postMessage({ action })
        waiting.set(action, answer.finally(() => waiting.delete(action)))
      }
      return waiting.get(action)
    },
    seen: (tag) => window.webkit.messageHandlers.joffreAlerts.postMessage({ action: "seen", tag }),
    openSettings: () => window.webkit.messageHandlers.joffreAlerts.postMessage({ action: "settings" })
  }

  window.joffreCall = { show: (alert) => window.webkit.messageHandlers.joffreCall.postMessage({ alert }) }

  document.addEventListener("turbo:before-render", ({ detail }) => show(detail.newBody))
  document.addEventListener("turbo:load", () => show(document.body))
  document.addEventListener("DOMContentLoaded", () => {
    const style = document.createElement("style")
    const tabbed = `body[data-player]:not([data-player=""]):is([data-level="0"], [data-level="1"]):not(.-immersive)`
    style.textContent = `
      ${tabbed} { padding-bottom: calc(64px + env(safe-area-inset-bottom)); }
      ${tabbed}:has(> .feedback-corner) { padding-bottom: calc(128px + env(safe-area-inset-bottom)); }
      ${tabbed} > .feedback-corner { bottom: calc(64px + env(safe-area-inset-bottom)); }
      body[data-player]:not([data-player=""]) .masthead .links { display: none; }
      [data-passkey-support-target="missing"] { display: none; }
    `
    document.head.append(style)
    show(document.body)
  })
})()
