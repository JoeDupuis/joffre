(() => {
  if (window.problems) return

  const MOST_STEPS = 30
  const MOST_REPORTS = 20
  const HOUR = 3600000
  const SAME_AGAIN_AFTER = 60000
  const SEND_AGAIN_AFTER = 30000
  const SEND_TIMEOUT = 15000
  const STEADY_AFTER = 5000
  const CHECK_EVERY = 10000
  const DOWN_CHECKS = 6
  const STARTS_WITHIN = 20000
  const STORE = "joffre:problems"
  const NETWORK_TROUBLE = /failed to fetch$|load failed|networkerror|network ?connection|network error|timed? ?out|aborted|cancelled/i
  const HANDLED_STATUS = /failed with \d{3}$/
  const FILE_TROUBLE = /module/i
  const MAINTENANCE = "X-Joffre-Maintenance"
  const NOISE = /ResizeObserver loop|^Script error\.?$/

  const { url, release } = document.currentScript.dataset
  const send = window.fetch
  const steps = []
  const toldAt = new Map()
  let waiting = []
  let reportedAt = []
  let sending = false
  let sendTimer = null
  let leaving = false
  let steadySince = Date.now()
  let downChecks = 0
  let toldDown = false
  let listener = null

  window.problems = { report, caught, happened, listen, details, describe, pathOf, quietly: send }

  function listen(callback) {
    listener = callback
  }

  function tell(name, fields = {}) {
    try {
      listener?.(name, fields)
    } catch {}
  }

  function happened(name, { error, detail = error?.message, ms } = {}) {
    note([ name, error?.name, detail ].filter(Boolean).join(": "))
    tell(name, { error: error?.name, detail, ms })
  }

  function report(name, { message = "", error, stack = error?.stack, requestId, steadily = false, told = false } = {}) {
    if (leaving) return

    message ||= error ? String(error.message || error) : ""
    if (!told) tell("error", { error: name, detail: message, id: requestId, place: placeOf(stack) })
    if ((!error && !navigator.onLine) || (steadily && !steady())) return

    const key = `${name}|${message}`
    reportedAt = reportedAt.filter((at) => Date.now() - at < HOUR)
    if (reportedAt.length >= MOST_REPORTS || Date.now() - (toldAt.get(key) ?? -Infinity) < SAME_AGAIN_AFTER) return

    toldAt.set(key, Date.now())
    reportedAt.push(Date.now())
    waiting.push({ at: Date.now(), name, message: message.slice(0, 1000), stack: stack?.slice(0, 8000), page: location.pathname, request_id: requestId, ...details() })
    note(`problem: ${name}`)
    flush()
  }

  function caught(error) {
    if (!isError(error) || error.name === "AbortError" || NOISE.test(error.message)) return

    const ours = isOurs(error.stack, error.message)
    if (!leaving) tell("error", { error: error.name || "Error", detail: ours ? error.message : undefined, place: placeOf(error.stack) })
    if (!ours || HANDLED_STATUS.test(error.message)) return
    if (isNetworkTrouble(error)) return

    report(error.name || "Error", { error, told: true })
  }

  function placeOf(stack) {
    const [ , file, position ] = String(stack || "").match(/\/([\w.-]+?)(?:-[0-9a-f]{8})?\.js(:\d+:\d+)/) || []
    return file && `${file}.js${position}`
  }

  function details() {
    const now = Date.now()
    return {
      release,
      screen: `${window.innerWidth}x${window.innerHeight}${matchMedia("(display-mode: standalone)").matches || navigator.standalone ? " installed" : ""}`,
      steps: steps.map(({ at, text }) => [ Math.round((now - at) / 1000), text ])
    }
  }

  function note(text) {
    steps.push({ at: Date.now(), text: text.slice(0, 200) })
    if (steps.length > MOST_STEPS) steps.shift()
  }

  function isError(error) {
    return error instanceof Error || error instanceof DOMException
  }

  function isNetworkTrouble(error) {
    return error.name === "TimeoutError" || (NETWORK_TROUBLE.test(error.message) && !FILE_TROUBLE.test(error.message))
  }

  function isOurs(stack, elsewhere = "") {
    const places = String(stack || "").match(/[\w-]+:\/\/[^\s)]+/g) || []
    const ours = `${location.origin}/assets/`
    return places.length === 0 || [ ...places, elsewhere ].some((place) => place.includes(ours))
  }

  function steady() {
    return !document.hidden && navigator.onLine && !leaving && Date.now() - steadySince > STEADY_AFTER
  }

  function unsettled() {
    steadySince = Date.now()
    downChecks = 0
  }

  async function flush() {
    clearTimeout(sendTimer)
    if (sending || waiting.length === 0) return

    sending = true
    const { at, ...problem } = waiting.shift()
    let kept = false
    try {
      const body = JSON.stringify({ ...problem, ago: Math.round((Date.now() - at) / 1000) })
      const response = await send(url, { method: "POST", headers: { "Content-Type": "application/json" }, body, keepalive: true, signal: AbortSignal.timeout(SEND_TIMEOUT) })
      kept = response.status === 429 || response.status >= 500
    } catch {
      kept = true
    }
    sending = false
    if (!kept) return flush()

    waiting.unshift({ at, ...problem })
    if (document.hidden) store()
    else sendTimer = setTimeout(flush, SEND_AGAIN_AFTER)
  }

  function stored() {
    try {
      return JSON.parse(localStorage.getItem(STORE)) || []
    } catch {
      return []
    }
  }

  function store() {
    if (waiting.length === 0) return

    try {
      localStorage.setItem(STORE, JSON.stringify([ ...stored(), ...waiting ].slice(-MOST_REPORTS)))
      waiting = []
    } catch {}
  }

  function takeBack() {
    const problems = stored()
    if (problems.length > 0) {
      localStorage.removeItem(STORE)
      waiting.unshift(...problems)
    }
    flush()
  }

  function describe(element) {
    const { id, classList, dataset } = element
    const link = element.closest("a[href]")
    const form = element.form || element.closest("form")
    return [
      `${element.localName}${id ? `#${id}` : ""}${[ ...classList ].map((name) => `.${name}`).join("")}`,
      dataset?.action && `[${dataset.action}]`,
      link && `to ${pathOf(link.href)}`,
      form && `in form ${pathOf(form.action)}`
    ].filter(Boolean).join(" ")
  }

  function pathOf(address) {
    try {
      const { origin, pathname } = new URL(address, document.baseURI)
      return origin === location.origin ? pathname : origin
    } catch {
      return "?"
    }
  }

  function inMaintenance(response) {
    if (!response.headers.has(MAINTENANCE)) return false

    location.reload()
    return true
  }

  function lookForMaintenance() {
    send("/up", { cache: "no-store", signal: AbortSignal.timeout(CHECK_EVERY) }).then(inMaintenance).catch(() => {})
  }

  window.fetch = async function(input, options) {
    const address = input?.url || String(input)
    const request = `${(options?.method || input?.method || "GET").toUpperCase()} ${pathOf(address)}`
    const startedAt = Date.now()

    try {
      const response = await send(input, options)
      if (request.includes(" /") && inMaintenance(response)) return response
      if (!response.ok || !request.includes(" /assets/")) note(`${request} ${response.status} in ${Date.now() - startedAt} ms`)
      if (!response.ok && request.includes(" /") && !isExpected(response.status, request)) {
        report(`Request answered ${response.status}`, { message: request, requestId: response.headers.get("X-Request-Id") || undefined })
      }
      return response
    } catch (error) {
      note(`${request} ${error?.name} after ${Date.now() - startedAt} ms`)
      if (error?.name !== "AbortError" && !leaving) tell("request failed", { error: error?.name, detail: error?.message, path: pathOf(address), ms: Date.now() - startedAt })
      throw error
    }
  }

  function isExpected(status, request) {
    return status === 401 || status === 422 || (status === 404 && request.includes(" /games/"))
  }

  const complain = console.error
  console.error = function(...details) {
    complain.apply(console, details)
    const error = details.find(isError)
    if (error) caught(error)
  }

  window.addEventListener("error", (event) => {
    const { target, error, message, filename } = event
    if (target instanceof Element) return fileFailed(target)
    if (isError(error)) return caught(error)
    if (NOISE.test(message)) return
    if (filename && isOurs(filename)) report("Error", { message, stack: `${filename}:${event.lineno}:${event.colno}` })
  }, { capture: true })

  function fileFailed(element) {
    const address = element.src || element.href
    if (!address && element.type !== "module") return

    const path = address ? pathOf(address) : "the app's scripts"
    note(`file failed: ${path}`)
    if (!address || (path.startsWith("/") && !path.startsWith("/photos/"))) report("File did not load", { message: path.replace(/-[0-9a-f]{8}(?=\.\w+$)/, "") })
  }

  window.addEventListener("unhandledrejection", ({ reason }) => caught(reason))

  function tapped({ target }) {
    if (!(target instanceof Element)) return

    const tap = describe(target.closest("a, button, input, select, textarea, label, summary, [role=button]") || target)
    note(`tap ${tap}`)
    tell("tap", { tap })
  }

  document.addEventListener("pointerdown", tapped, { capture: true })
  document.addEventListener("click", (event) => event.detail === 0 && tapped(event), { capture: true })

  function sendScreenCode({ target }) {
    const link = target instanceof Element && target.closest("a[data-feedback-link]")
    const code = document.querySelector("[data-screen-code]")?.dataset.screenCode
    if (!link || !code) return

    const address = new URL(link.href)
    address.searchParams.set("screen_code", code)
    link.href = address
  }

  for (const press of [ "click", "auxclick", "contextmenu" ]) document.addEventListener(press, sendScreenCode, { capture: true })

  document.addEventListener("turbo:load", () => note(`page ${location.pathname}`))

  document.addEventListener("turbo:fetch-request-error", ({ detail: { request, error } }) => {
    if (error?.name === "AbortError" || request?.headers?.["X-Sec-Purpose"] === "prefetch") return
    report("Page did not load", { message: `${request?.method || "GET"} ${pathOf(request?.url)}`, steadily: true })
  })

  document.addEventListener("formdata", ({ target, formData }) => {
    if (target.dataset.problemDetails) formData.set("details", JSON.stringify(details()))
  })

  document.addEventListener("visibilitychange", () => {
    happened(document.hidden ? "left the app" : "came back")
    unsettled()
    if (document.hidden) store()
    else takeBack()
  })
  window.addEventListener("online", () => {
    happened("back online")
    unsettled()
    flush()
  })
  window.addEventListener("offline", () => happened("offline"))
  window.addEventListener("beforeunload", () => {
    leaving = true
    setTimeout(() => { leaving = false }, STEADY_AFTER)
  })
  window.addEventListener("pagehide", () => {
    leaving = true
    store()
  })
  window.addEventListener("pageshow", () => {
    leaving = false
    unsettled()
  })

  setInterval(() => {
    const down = steady() && document.querySelector("turbo-cable-stream-source:not([connected])")
    downChecks = down ? downChecks + 1 : 0
    if (down) lookForMaintenance()
    if (!down && steady()) toldDown = false
    if (downChecks < DOWN_CHECKS || toldDown) return

    toldDown = true
    report("Live connection down", { message: "No live updates for a minute" })
  }, CHECK_EVERY)

  setTimeout(() => {
    if (!window.Stimulus) report("App did not start", { steadily: true })
  }, STARTS_WITHIN)

  takeBack()
})()
