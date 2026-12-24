(() => {
  const show = (body) => {
    if (!body?.dataset.level) return

    window.webkit.messageHandlers.joffreApp.postMessage({
      path: window.location.pathname,
      tabs: Boolean(body.dataset.player) && Number(body.dataset.level) < 2 && !body.classList.contains("-immersive"),
      table: body.classList.contains("-immersive")
    })
  }

  delete window.PublicKeyCredential

  document.addEventListener("turbo:before-render", ({ detail }) => show(detail.newBody))
  document.addEventListener("turbo:load", () => show(document.body))
  document.addEventListener("DOMContentLoaded", () => {
    const style = document.createElement("style")
    style.textContent = `
      body[data-player]:not([data-player=""]):is([data-level="0"], [data-level="1"]):not(.-immersive) { padding-bottom: calc(64px + env(safe-area-inset-bottom)); }
      body[data-player]:not([data-player=""]) .masthead .links { display: none; }
      [data-passkey-support-target="missing"] { display: none; }
    `
    document.head.append(style)
    show(document.body)
  })
})()
