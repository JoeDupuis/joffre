import { Turbo } from "@hotwired/turbo-rails"

const BUSY_FORM_STATES = ["requesting", "waiting", "receiving", "stopping"]
const DELAY = 150
const { session, StreamActions } = Turbo

let waiting = null
let timer = null

function busy() {
  const { currentVisit, formSubmission } = session.navigator
  return Boolean(currentVisit) || BUSY_FORM_STATES.includes(formSubmission?.state)
}

function run() {
  if (busy()) {
    timer = setTimeout(run, DELAY)
    return
  }

  const { url, options } = waiting
  timer = waiting = null
  if (url === document.baseURI) session.debouncedRefresh(url, options)
}

export function refresh(url = document.baseURI, options = {}) {
  if (options.requestId && session.recentRequests.has(options.requestId)) return

  waiting = { url, options }
  timer ||= setTimeout(run, DELAY)
}

StreamActions.refresh = function() {
  refresh(this.baseURI, {
    method: this.getAttribute("method"),
    requestId: this.requestId,
    scroll: this.getAttribute("scroll")
  })
}

document.addEventListener("turbo:before-fetch-request", (event) => {
  if (event.detail.url?.href === document.baseURI) event.detail.fetchRequest = null
}, { capture: true })

document.addEventListener("turbo:before-morph-attribute", (event) => {
  if (event.target.localName === "turbo-cable-stream-source" && event.detail.attributeName === "connected") event.preventDefault()
})
