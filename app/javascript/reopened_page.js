(() => {
  if (window.reopenedPage) return

  const MOST_TRIES = 3
  const TIMEOUT = 5000
  const REST_AFTER_FAILURE = 10000
  const REFUSED = "X-Joffre-Page-Outdated"
  const { url } = document.currentScript.dataset
  const send = window.fetch
  let renewing = null
  let tries = 0
  let failedAt = -Infinity

  window.reopenedPage = { ready }

  function meta(name) {
    return document.querySelector(`meta[name='${name}']`)
  }

  function outdated() {
    const page = meta("browser-session")?.content
    const [ , browser ] = document.cookie.match(/(?:^|; )browser_session=([^;]*)/) || []
    return Boolean(page) && page !== browser
  }

  async function ready() {
    let renewed = false
    while (outdated() && tries < MOST_TRIES && Date.now() - failedAt > REST_AFTER_FAILURE) {
      if (!await renew()) return renewed

      renewed = true
    }
    if (!outdated()) tries = 0
    return renewed
  }

  function renew() {
    renewing ||= askForToken().then((renewed) => {
      failedAt = renewed ? -Infinity : Date.now()
      renewing = null
      return renewed
    })
    return renewing
  }

  async function askForToken() {
    try {
      const response = await send(url, { cache: "no-store", headers: { Accept: "application/json" }, signal: AbortSignal.timeout(TIMEOUT) })
      if (!response.ok) return false

      const { id, token } = await response.json()
      tries++
      meta("browser-session")?.setAttribute("content", id)
      meta("csrf-token")?.setAttribute("content", token)
      document.querySelectorAll("input[name='authenticity_token']").forEach((input) => { input.value = token })
      window.problems?.happened?.("reopened page renewed")
      return true
    } catch {
      return false
    }
  }

  function isOurs(input) {
    return new URL(input?.url || input, document.baseURI).origin === location.origin
  }

  function changesSomething(input, options) {
    return ![ "GET", "HEAD" ].includes((options?.method || input?.method || "GET").toUpperCase())
  }

  function withToken(input, options) {
    const headers = new Headers(options?.headers || input?.headers)
    headers.set("X-CSRF-Token", meta("csrf-token")?.content || "")
    return { ...options, headers }
  }

  window.fetch = async function(input, options) {
    if (!isOurs(input)) return send(input, options)

    const renewed = await ready()
    if (!changesSomething(input, options)) return send(input, options)

    const response = await send(input, renewed ? withToken(input, options) : options)
    if (!response.headers.has(REFUSED) || input instanceof Request) return response

    return await renew() ? send(input, withToken(input, options)) : response
  }

  ready()
})()
