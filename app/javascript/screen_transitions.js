const root = document.documentElement
const calm = window.matchMedia("(prefers-reduced-motion: reduce)")

let shown = null
let running = null
let swiped = false

function describe(body) {
  return {
    level: Number(body.dataset.level),
    table: Boolean(body.querySelector(":scope > .table-app")),
    path: window.location.pathname
  }
}

function choose(from, to) {
  if (to.table && !from.table) return "raise"
  if (from.table && !to.table) return "lower"
  if (to.level > from.level) return "forward"
  if (to.level < from.level) return "back"
  if (to.path !== from.path) return "fade"
}

function clear() {
  running = null
  delete root.dataset.transition
  delete root.dataset.arriving
}

async function animate(kind, change) {
  delete root.dataset.arriving
  root.dataset.transition = kind

  const transition = document.startViewTransition(async () => {
    await change()
    root.dataset.arriving = ""
  })
  running = transition
  transition.ready.catch(() => {})
  transition.finished.catch(() => {}).then(() => running === transition && clear())

  await transition.updateCallbackDone
}

document.addEventListener("turbo:before-render", (event) => {
  const { newBody, render } = event.detail
  if (!shown || !newBody?.dataset.level) return

  const next = describe(newBody)
  const kind = choose(shown, next)
  const still = !document.startViewTransition || calm.matches || swiped || document.hidden
  shown = next

  event.detail.render = async (currentBody, replacement) => {
    if (kind && !still) return animate(kind, () => render(currentBody, replacement))

    await running?.finished.catch(() => {})
    await render(currentBody, replacement)
  }
})

document.addEventListener("turbo:visit", (event) => {
  if (event.detail.action !== "restore") swiped = false
})

document.addEventListener("turbo:load", () => {
  shown = describe(document.body)
  swiped = false
})

window.addEventListener("popstate", (event) => {
  swiped = Boolean(event.hasUAVisualTransition)
}, { capture: true })

window.addEventListener("pointerdown", () => {
  if ("arriving" in root.dataset) running?.skipTransition()
}, { capture: true })
