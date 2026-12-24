(() => {
  if (window.traces || !window.problems?.describe) return

  const SEND_EVERY = 30000
  const MOST_ROWS = 50
  const MOST_TAPS = 5
  const TAP_COUNTS_FOR = 1000
  const SLOW_FILE = 500
  const SLOW_TAP = 200
  const SLOW_WORK = 200
  const FILE = /\.\w+$/
  const { url, release } = document.currentScript.dataset
  const { describe, pathOf } = window.problems
  const taps = []
  const slowTaps = new Set()
  let rows = []
  let visit = null

  window.traces = { flush }

  function add(name, startTime, fields) {
    rows.push({ name, startTime, ...fields })
    if (rows.length >= MOST_ROWS) flush()
  }

  function flush() {
    if (rows.length === 0) return

    const now = performance.now()
    const body = {
      release,
      screen: `${window.innerWidth}x${window.innerHeight}${matchMedia("(display-mode: standalone)").matches || navigator.standalone ? " installed" : ""}`,
      network: navigator.connection?.effectiveType,
      rows: rows.map(({ startTime, ...row }) => ({ ...row, ago: now - startTime }))
    }
    rows = []
    navigator.sendBeacon(url, new Blob([ JSON.stringify(body) ], { type: "application/json" }))
  }

  function watch(type, options, record) {
    if (!PerformanceObserver.supportedEntryTypes?.includes(type)) return
    new PerformanceObserver((list) => list.getEntries().forEach(record)).observe({ type, buffered: true, ...options })
  }

  function loading(entry) {
    return {
      id: entry.serverTiming?.find(({ name }) => name === "trace")?.description,
      path: pathOf(entry.name),
      ms: entry.duration,
      connect_ms: entry.requestStart && entry.requestStart - entry.fetchStart,
      wait_ms: entry.requestStart && entry.responseStart - entry.requestStart,
      download_ms: entry.responseStart && entry.responseEnd - entry.responseStart,
      redirect_ms: entry.redirectEnd ? entry.redirectEnd - entry.redirectStart : undefined,
      status: entry.responseStatus || undefined,
      bytes: entry.transferSize
    }
  }

  function tapBefore(startTime) {
    const tap = taps.findLast(({ at }) => at <= startTime && startTime - at < TAP_COUNTS_FOR)
    return tap && { tap: tap.text, tap_ms: startTime - tap.at }
  }

  function worthTelling({ name, duration }) {
    const path = pathOf(name)
    if (path === url) return false
    return duration >= SLOW_FILE || (path.startsWith("/") && !FILE.test(path) && !path.startsWith("/photos/"))
  }

  watch("navigation", {}, (entry) => {
    if (!entry.loadEventEnd) return

    const shown = performance.getEntriesByName("first-contentful-paint")[0]?.startTime
    add("page", entry.startTime, { ...loading(entry), ready_ms: entry.domContentLoadedEventEnd, shown_ms: shown })
  })

  watch("resource", {}, (entry) => {
    if (worthTelling(entry)) add("request", entry.startTime, { ...loading(entry), ...tapBefore(entry.startTime) })
  })

  watch("event", { durationThreshold: SLOW_TAP }, ({ name, startTime, duration, interactionId, processingStart, target }) => {
    if (!interactionId || slowTaps.has(interactionId) || !/^(pointer|click|key)/.test(name)) return

    slowTaps.add(interactionId)
    add("tap", startTime, { ms: duration, wait_ms: processingStart - startTime, tap: target instanceof Element ? describe(target) : undefined, path: location.pathname })
  })

  watch("longtask", {}, ({ startTime, duration }) => {
    if (duration >= SLOW_WORK) add("freeze", startTime, { ms: duration, path: location.pathname })
  })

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

  document.addEventListener("turbo:load", () => {
    const shown = visit
    visit = null
    if (shown) requestAnimationFrame(() => add("visit", shown.startTime, { path: shown.path, ms: performance.now() - shown.startTime, ...tapBefore(shown.startTime) }))
  })

  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) return

    visit = null
    flush()
  })
  window.addEventListener("pagehide", flush)
  setInterval(flush, SEND_EVERY)
})()
