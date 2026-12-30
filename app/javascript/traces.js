(() => {
  if (window.traces || !window.problems?.listen) return

  const SEND_EVERY = 30000
  const MOST_ROWS = 25
  const MOST_KEPT = 200
  const MOST_TAPS = 5
  const TAP_COUNTS_FOR = 1000
  const SLOW_FILE = 500
  const SLOW_TAP = 200
  const SLOW_WORK = 200
  const MOST_SAID = 30
  const SAID_AGAIN_AFTER = 10000
  const MINUTE = 60000
  const LONGEST_DETAIL = 300
  const CHECK_EVERY = 5000
  const LONGEST_CHECK = 15000
  const TABLE = /^\/games\/\d+$/
  const VISIT = "joffre:visit"
  const KEPT = "joffre:visit:kept"
  const PLAYER = "joffre:visit:player"
  const WAITING = "joffre:visit:waiting"
  const REPEATING = [ "console", "error", "request failed" ]
  const WORTH_KEEPING = [ "error", "request failed", "form sent", "passkey asked", "passkey picked from suggestions" ]
  const MESSAGES = "[role=alert], [role=status], .error-display li"
  const FILE = /\.\w+$/
  const { url, release } = document.currentScript.dataset
  const { describe, pathOf, listen, quietly } = window.problems
  let visitor = visitId()
  const said = new Map()
  const shown = new WeakMap()
  const taps = []
  const slowTaps = new Set()
  let rows = []
  let visit = null
  let checking = null
  let kept = Boolean(recall(KEPT))

  takeBack()
  checkPlayer()
  window.traces = { flush }

  function visitId() {
    const id = recall(VISIT) || crypto.randomUUID?.()
    remember(VISIT, id)
    return id
  }

  function player() {
    return Number(document.body.dataset.player) || undefined
  }

  function checkPlayer() {
    const now = String(player() || "")
    const before = recall(PLAYER)
    if (before && before !== now) {
      flush()
      rows = []
      kept = false
      remember(KEPT, null)
      remember(VISIT, null)
      visitor = visitId()
    }
    remember(PLAYER, now)
    if (now) keepVisit()
  }

  function add(name, startTime, fields) {
    const by = player()
    rows.push({ name, at: Date.now() - performance.now() + startTime, player: by, ...fields })
    if (rows.length > MOST_KEPT) rows.shift()
    if (by || WORTH_KEEPING.includes(name)) keepVisit()
    if (rows.length >= MOST_ROWS) flush()
  }

  function keepVisit() {
    if (kept) return

    kept = true
    remember(KEPT, "1")
  }

  function flush() {
    if (!kept || !navigator.onLine) return

    while (rows.length > 0) {
      const now = Date.now()
      const batch = rows.slice(0, MOST_ROWS)
      const body = {
        release,
        visit: visitor,
        screen: `${window.innerWidth}x${window.innerHeight}${matchMedia("(display-mode: standalone)").matches || navigator.standalone ? " installed" : ""}`,
        network: navigator.connection?.effectiveType,
        rows: batch.map(({ at, ...row }) => ({ ...row, ago: now - at }))
      }
      if (!navigator.sendBeacon?.(url, new Blob([ JSON.stringify(body) ], { type: "application/json" }))) return
      rows = rows.slice(batch.length)
    }
    remember(WAITING, null)
  }

  function recall(key) {
    try {
      return sessionStorage.getItem(key)
    } catch {
      return null
    }
  }

  function remember(key, value) {
    try {
      if (value) sessionStorage.setItem(key, value)
      else sessionStorage.removeItem(key)
    } catch {}
  }

  function takeBack() {
    try {
      rows = [ ...JSON.parse(recall(WAITING)) || [], ...rows ].slice(-MOST_KEPT)
    } catch {}
    remember(WAITING, null)
  }

  function leave() {
    endCheck()
    flush()
    remember(WAITING, rows.length > 0 ? JSON.stringify(rows) : null)
  }

  function watch(type, options, record) {
    if (!PerformanceObserver.supportedEntryTypes?.includes(type)) return
    new PerformanceObserver((list) => list.getEntries().forEach(record)).observe({ type, buffered: true, ...options })
  }

  function loading(entry) {
    const said = (part) => entry.serverTiming?.find(({ name }) => name === part)
    return {
      id: said("trace")?.description,
      path: pathOf(entry.name),
      ms: entry.duration,
      connect_ms: entry.requestStart && entry.requestStart - entry.fetchStart,
      wait_ms: entry.requestStart && entry.responseStart - entry.requestStart,
      download_ms: entry.responseStart && entry.responseEnd - entry.responseStart,
      edge_ms: said("edge")?.duration,
      origin_ms: said("origin")?.duration,
      redirect_ms: entry.redirectEnd ? entry.redirectEnd - entry.redirectStart : undefined,
      status: entry.responseStatus || undefined,
      bytes: entry.transferSize
    }
  }

  function tapBefore(startTime) {
    const tap = taps.filter(({ at }) => at <= startTime && startTime - at < TAP_COUNTS_FOR).pop()
    return tap && { tap: tap.text, tap_ms: startTime - tap.at }
  }

  function worthTelling({ name, duration }) {
    const path = pathOf(name)
    if (path === url || path === "/up" || path.startsWith("/cdn-cgi/")) return false
    return duration >= SLOW_FILE || (path.startsWith("/") && !FILE.test(path) && !path.startsWith("/photos/"))
  }

  watch("navigation", {}, (entry) => {
    if (!entry.loadEventEnd) return

    const painted = performance.getEntriesByName("first-contentful-paint")[0]?.startTime
    add("page", entry.startTime, { ...loading(entry), ready_ms: entry.domContentLoadedEventEnd, shown_ms: painted })
  })

  watch("resource", {}, (entry) => {
    if (worthTelling(entry)) add("request", entry.startTime, { ...loading(entry), ...tapBefore(entry.startTime) })
  })

  watch("event", { durationThreshold: SLOW_TAP }, ({ name, startTime, duration, interactionId, processingStart, target }) => {
    if (!interactionId || slowTaps.has(interactionId) || !/^(pointer|click|key)/.test(name)) return

    slowTaps.add(interactionId)
    add("slow tap", startTime, { ms: duration, wait_ms: processingStart - startTime, tap: target instanceof Element ? describe(target) : undefined, path: location.pathname })
  })

  watch("longtask", {}, ({ startTime, duration }) => {
    if (duration >= SLOW_WORK) add("freeze", startTime, { ms: duration, path: location.pathname })
  })

  async function ask(part, path) {
    try {
      const response = await quietly(path, { cache: "no-store", signal: AbortSignal.timeout(LONGEST_CHECK) })
      await response.text()
      part.error = response.ok ? null : `Status${response.status}`
    } catch (error) {
      part.error = error?.name || "Error"
    }
    part.ms = performance.now() - part.startTime
  }

  async function checkPath() {
    const startTime = performance.now()
    if (player() && TABLE.test(location.pathname) && !document.hidden && navigator.onLine && AbortSignal.timeout) {
      const city = { startTime, error: "Unfinished" }
      const server = { startTime, error: "Unfinished" }
      const check = checking = { startTime, path: location.pathname, city, server }
      await Promise.all([ ask(city, "/cdn-cgi/trace"), ask(server, "/up") ])
      if (checking === check) endCheck()
    }
    setTimeout(checkPath, Math.max(0, CHECK_EVERY - (performance.now() - startTime)))
  }

  function endCheck() {
    if (!checking) return

    const { startTime, path, city, server } = checking
    checking = null
    const ms = performance.now() - startTime
    const error = [ city.error && `City ${city.error}`, server.error && `Server ${server.error}` ].filter(Boolean).join(" ")
    add("path check", startTime, { path, ms, city_ms: city.ms ?? ms, server_ms: server.ms ?? ms, error })
  }

  function tapped({ target, timeStamp }) {
    if (!(target instanceof Element)) return

    taps.push({ at: timeStamp, text: describe(target.closest("a, button, input, select, textarea, label, summary, [role=button]") || target) })
    if (taps.length > MOST_TAPS) taps.shift()
  }

  document.addEventListener("pointerdown", tapped, { capture: true })
  document.addEventListener("click", tapped, { capture: true })

  document.addEventListener("turbo:visit", ({ detail }) => {
    visit = document.hidden ? null : { startTime: performance.now(), path: pathOf(detail.url) }
  })

  document.addEventListener("submit", ({ target }) => {
    const path = pathOf(target.action)
    if (path !== "/locale") say("form sent", { path })
  }, { capture: true })

  document.addEventListener("turbo:load", () => {
    checkPlayer()
    const ended = visit
    visit = null
    if (ended) requestAnimationFrame(() => add("visit", ended.startTime, { path: ended.path, ms: performance.now() - ended.startTime, ...tapBefore(ended.startTime) }))
  })

  function saidEnough(name, text) {
    const now = Date.now()
    const before = (said.get(name) || []).filter(({ at }) => now - at < MINUTE)
    said.set(name, before)
    if (before.length >= MOST_SAID || before.some((one) => one.text === text && now - one.at < SAID_AGAIN_AFTER)) return true

    before.push({ at: now, text })
    return false
  }

  function say(name, fields) {
    const detail = fields.detail && String(fields.detail).slice(0, LONGEST_DETAIL).replace(/\p{Surrogate}/gu, "")
    const row = { path: location.pathname, ...fields, detail }
    if (REPEATING.includes(name) && saidEnough(name, [ row.level, row.error, row.path, row.place, detail ].join(" "))) return
    add(name, performance.now(), row)
  }

  function inWords(value) {
    if (typeof value === "string") return value
    if (value === null || typeof value !== "object") return typeof value === "function" ? "function" : String(value)
    return value instanceof Element ? describe(value) : value.constructor?.name || "Object"
  }

  function listenToConsole(level) {
    const speak = console[level]
    console[level] = function(...details) {
      speak.apply(console, details)
      try {
        if (level !== "error" || !details.some((detail) => detail instanceof Error || detail instanceof DOMException)) say("console", { level, detail: details.map(inWords).join(" ") })
      } catch {}
    }
  }

  function lookForMessages() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    document.querySelectorAll(MESSAGES).forEach((element) => {
      const words = [ ...element.childNodes ].filter(({ nodeType }) => nodeType === Node.TEXT_NODE).map(({ data }) => data).join("").trim()
      const showing = words && element.getClientRects().length > 0 ? words : ""
      if (showing === (shown.get(element) || "")) return

      shown.set(element, showing)
      if (showing) say("message", { detail: showing })
    })
  }

  listen(say)
  ;[ "debug", "log", "info", "warn", "error" ].forEach(listenToConsole)
  new MutationObserver(lookForMessages).observe(document.documentElement, { childList: true, subtree: true, characterData: true, attributeFilter: [ "hidden", "data-turbo-preview" ] })
  lookForMessages()

  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) return remember(WAITING, null)

    visit = null
    leave()
  })
  window.addEventListener("pagehide", leave)
  window.addEventListener("pageshow", ({ persisted }) => {
    if (!persisted) return

    rows = []
    takeBack()
    kept = Boolean(recall(KEPT))
    visitor = visitId()
    checkPlayer()
  })
  window.addEventListener("online", flush)
  setInterval(flush, SEND_EVERY)
  setTimeout(checkPath, CHECK_EVERY)
})()
