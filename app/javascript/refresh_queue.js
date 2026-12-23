import { Turbo } from "@hotwired/turbo-rails"

const BUSY_FORM_STATES = ["requesting", "waiting", "receiving", "stopping"]
const RETRY_DELAY = 100
const { session, StreamActions } = Turbo

let waiting = null
let timer = null

function busy() {
  const { currentVisit, formSubmission } = session.navigator
  return Boolean(currentVisit) || BUSY_FORM_STATES.includes(formSubmission?.state)
}

function retry() {
  timer = null
  if (!waiting) return
  if (busy()) return schedule()

  const { url, options } = waiting
  waiting = null
  if (url === document.baseURI) session.refresh(url, options)
}

function schedule() {
  timer ||= setTimeout(retry, RETRY_DELAY)
}

export function refresh(url = document.baseURI, options = {}) {
  if (options.requestId && session.recentRequests.has(options.requestId)) return
  if (!busy()) return session.refresh(url, options)

  waiting = { url, options }
  schedule()
}

StreamActions.refresh = function() {
  refresh(this.baseURI, {
    method: this.getAttribute("method"),
    requestId: this.requestId,
    scroll: this.getAttribute("scroll")
  })
}
