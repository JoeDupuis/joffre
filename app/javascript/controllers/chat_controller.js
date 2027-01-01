import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { hush } from "call"
import { play } from "sounds"

const REQUEST_TIMEOUT = 15000
const CONNECTION_WAIT = 1500
const LONGEST_RETRY = 15000
const BUBBLE_TIME = 6000
const BUBBLE_TIME_PER_LETTER = 50
const BUBBLE_MARGIN = 8
const BUBBLE_GAP = 11
const SHORT_FELT = 200
const LOOK_AGAIN = 500
const NEAR_THE_END = 80
const DOCKED = "(min-width: 1000px) and (min-height: 500px)"
const KEY = "joffre:chat"
const LOCALES = { en: "en-CA", fr: "fr-CA" }

const offsetOf = (time) => {
  const [, sign, hours, minutes] = time.match(/([+-])(\d\d):(\d\d)$/) || [null, "+", 0, 0]
  return (sign === "-" ? -1 : 1) * (Number(hours) * 60 + Number(minutes)) * 60000
}

Turbo.StreamActions.seen ||= () => {}
Turbo.StreamActions.talk = () => document.dispatchEvent(new CustomEvent("chat:talk"))

export default class extends Controller {
  static targets = ["panel", "behind", "opener", "count", "log", "list", "empty", "problem", "field"]
  static values = { url: String, readingUrl: String }

  connect() {
    this.read = Infinity
    this.sentRead = 0
    this.waiting = []
    this.docked = window.matchMedia(DOCKED)
    this.listeners = new AbortController()
    this.started = false
    if (this.hasPanelTarget) this.start()
  }

  start() {
    this.started = true
    const { signal } = this.listeners
    document.addEventListener("chat:talk", () => this.sync(), { signal })
    document.addEventListener("visibilitychange", () => this.sync(), { signal })
    document.addEventListener("turbo:render", () => this.updateOpeners(), { signal })
    document.addEventListener("turbo:morph", () => this.updateOpeners(), { signal })
    document.addEventListener("turbo:before-cache", () => this.leavePage(), { signal })
    window.addEventListener("pageshow", (event) => event.persisted && this.sync(), { signal })
    window.addEventListener("online", () => this.sync(), { signal })
    window.addEventListener("resize", () => this.removeBubbles(), { signal })
    this.docked.addEventListener("change", () => this.arrange(), { signal })
    window.visualViewport?.addEventListener("resize", () => this.fitKeyboard(), { signal })
    window.visualViewport?.addEventListener("scroll", () => this.fitKeyboard(), { signal })

    this.stream = document.getElementById("game-stream")
    this.observer = new MutationObserver(() => this.stream.hasAttribute("connected") && this.sync())
    if (this.stream) this.observer.observe(this.stream, { attributes: true, attributeFilter: ["connected"] })

    if (this.docked.matches && this.remembered) this.panelTarget.hidden = false
    this.arrange()
    if (!this.stream || this.stream.hasAttribute("connected")) this.sync()
    else this.retryTimer = setTimeout(() => this.sync(), CONNECTION_WAIT)
  }

  logTargetConnected(log) {
    this.logSize?.disconnect()
    this.followEnd = true
    this.logSize = new ResizeObserver(() => this.followEnd && this.scrollToEnd())
    this.logSize.observe(log)
  }

  logTargetDisconnected(log) {
    this.logSize?.unobserve(log)
  }

  scrolled() {
    this.followEnd = this.atEnd
  }

  panelTargetConnected(panel) {
    if (!this.listeners || !this.listening) return
    if (!this.started) return this.start()

    const old = this.panelTargets.filter((other) => other !== panel)
    if (old.length === 0) return

    old.forEach((other) => {
      other.nextElementSibling?.matches(".chat-shade") && other.nextElementSibling.remove()
      other.remove()
    })
    this.removeBubbles()
    this.waiting = []
    this.read = Infinity
    if (this.docked.matches && this.remembered) panel.hidden = false
    this.arrange()
    this.sync()
  }

  disconnect() {
    this.listeners.abort()
    this.observer?.disconnect()
    clearTimeout(this.retryTimer)
    clearTimeout(this.waitingTimer)
    this.logSize?.disconnect()
    this.removeBubbles()
  }

  leavePage() {
    this.removeBubbles()
    if (!this.docked.matches) this.panelTarget.hidden = true
    this.arrange()
  }

  toggle() {
    if (this.isOpen) this.close()
    else this.open()
  }

  open() {
    this.panelTarget.hidden = false
    this.remember(true)
    this.arrange()
    this.removeBubbles()
    this.waiting = []
    this.scrollToEnd()
    if (this.docked.matches && this.hasFieldTarget) this.fieldTarget.focus()
    else this.panelTarget.focus({ preventScroll: true })
    this.markRead()
  }

  close() {
    if (!this.isOpen) return

    this.panelTarget.hidden = true
    this.remember(false)
    this.arrange()
    this.openerTargets.find((opener) => opener.offsetParent)?.focus({ preventScroll: true })
  }

  escape(event) {
    event.stopPropagation()
    this.close()
  }

  arrange() {
    if (this.hasBehindTarget) this.behindTarget.inert = this.isOpen && !this.docked.matches
    this.showExpanded()
    this.fitKeyboard()
  }

  updateOpeners() {
    this.showCount()
    this.showExpanded()
  }

  showExpanded() {
    if (!this.hasPanelTarget) return

    this.openerTargets.forEach((opener) => opener.setAttribute("aria-expanded", this.isOpen))
  }

  fitKeyboard() {
    const view = window.visualViewport
    if (!view || view.scale > 1.01) return

    const covered = Math.max(0, window.innerHeight - view.height - view.offsetTop)
    this.panelTarget.style.setProperty("--keyboard", `${covered}px`)
  }

  get isOpen() {
    return !this.panelTarget.hidden
  }

  get remembered() {
    try {
      return localStorage.getItem(KEY) === "open"
    } catch {
      return false
    }
  }

  remember(open) {
    if (!this.docked.matches) return

    try {
      localStorage.setItem(KEY, open ? "open" : "closed")
    } catch {}
  }

  async sync() {
    if (document.hidden) return
    if (this.syncing) {
      this.stale = true
      return
    }

    clearTimeout(this.retryTimer)
    this.syncing = true
    this.stale = false
    const after = this.fromStart ? 0 : this.last
    this.fromStart = false
    const list = this.listTarget
    try {
      const response = await fetch(`${this.urlValue}?after=${after}`, { headers: { Accept: "text/html" }, cache: "no-store", signal: AbortSignal.timeout(REQUEST_TIMEOUT) })
      if (response.redirected || response.status === 404) return
      if (!response.ok) throw new Error(`Messages request failed with ${response.status}`)

      const page = await response.text()
      if (this.listening && list === this.listTarget) this.receive(page)
      this.retryDelay = null
    } catch (error) {
      window.problems?.caught(error)
      if (this.listening) this.retry()
    } finally {
      this.syncing = false
      if (this.stale && this.listening) this.sync()
    }
  }

  retry() {
    this.retryDelay = Math.min((this.retryDelay || 1000) * 2, LONGEST_RETRY)
    this.retryTimer = setTimeout(() => this.sync(), this.retryDelay)
  }

  get listening() {
    return !this.listeners.signal.aborted
  }

  receive(html) {
    const page = document.createElement("template")
    page.innerHTML = html
    const template = page.content.querySelector("template")
    const first = this.read === Infinity
    const atEnd = this.atEnd
    this.openerTargets.forEach((opener) => opener.hidden = template.dataset.open !== "true")
    this.offset = offsetOf(template.dataset.now)
    this.read = Math.max(first ? 0 : this.read, Number(template.dataset.read))

    this.hideSilenced(JSON.parse(template.dataset.silenced))

    const added = Array.from(template.content.children).filter((item) => !document.getElementById(item.id))
    added.forEach((item) => this.insert(item))
    this.mark()
    this.emptyTarget.hidden = this.messages.length > 0
    if (added.length > 0 && (atEnd || added.some((item) => this.isYours(item)))) this.scrollToEnd()

    const news = first ? [] : added.filter((item) => !this.isYours(item) && item.dataset.fresh === "true" && this.idOf(item) > this.read)
    if (news.length > 0) this.announce(news)
    if (!first && !this.isOpen && this.hasBehindTarget) added.filter((item) => this.isYours(item) && item.dataset.fresh === "true").slice(-1).forEach((item) => this.showBubble(item))
    this.markRead()
    this.showCount()
    this.removeReadBubbles()
  }

  hideSilenced(users) {
    hush(users)
    const heardAgain = this.silenced?.some((user) => !users.includes(user))
    this.silenced = users
    if (heardAgain) {
      this.fromStart = true
      this.sync()
    }
    const hidden = this.messages.filter((message) => users.includes(Number(message.dataset.user)))
    if (hidden.length === 0) return

    hidden.forEach((message) => {
      this.behindElement?.querySelectorAll(`.chat-bubble[data-id="${message.dataset.id}"]`).forEach((bubble) => bubble.remove())
      message.remove()
    })
    this.waiting = this.waiting.filter((message) => !hidden.includes(message))
  }

  get behindElement() {
    return this.hasBehindTarget ? this.behindTarget : null
  }

  insert(item) {
    const next = this.messages.find((message) => this.idOf(message) > this.idOf(item))
    const time = item.querySelector("time")
    time.textContent = new Intl.DateTimeFormat(this.locale, { hour: "numeric", minute: "2-digit", timeZone: "UTC" }).format(new Date(Date.parse(time.dateTime) + offsetOf(time.dateTime)))
    this.listTarget.insertBefore(item, next || null)
  }

  mark() {
    let day = null
    let hand = null
    this.messages.forEach((message) => {
      const itsDay = this.dayOf(message)
      const itsHand = message.dataset.hand || null
      const parts = [ itsDay !== day && itsDay, (itsHand !== hand || itsDay !== day) && itsHand ].filter(Boolean)
      day = itsDay
      hand = itsHand

      const text = parts.join(" · ")
      const before = message.previousElementSibling
      const current = before?.classList.contains("mark") ? before : null
      if (current?.textContent === text) return

      current?.remove()
      if (!text) return
      const mark = document.createElement("li")
      mark.className = "mark"
      mark.textContent = text
      message.before(mark)
    })
  }

  dayOf(message) {
    const { dateTime } = message.querySelector("time")
    const date = new Date(Date.parse(dateTime) + offsetOf(dateTime))
    const ago = Math.floor((Date.now() + this.offset) / 86400000) - Math.floor(date / 86400000)
    const text = ago >= 0 && ago < 2
      ? new Intl.RelativeTimeFormat(this.locale, { numeric: "auto" }).format(-ago, "day")
      : new Intl.DateTimeFormat(this.locale, { weekday: "long", month: "long", day: "numeric", timeZone: "UTC" }).format(date)
    return text.charAt(0).toLocaleUpperCase(this.locale) + text.slice(1)
  }

  get locale() {
    return LOCALES[document.documentElement.lang] || "en-CA"
  }

  get messages() {
    return Array.from(this.listTarget.querySelectorAll(":scope > .message"))
  }

  get last() {
    return this.messages.length > 0 ? this.idOf(this.messages.at(-1)) : 0
  }

  get atEnd() {
    const log = this.logTarget
    return log.scrollHeight - log.scrollTop - log.clientHeight < NEAR_THE_END
  }

  scrollToEnd() {
    this.logTarget.scrollTop = this.logTarget.scrollHeight
  }

  idOf(message) {
    return Number(message.dataset.id)
  }

  isYours(message) {
    return message.dataset.yours === "true"
  }

  showCount() {
    if (!this.hasListTarget) return

    const count = this.messages.filter((message) => !this.isYours(message) && message.dataset.bot !== "true" && this.idOf(message) > this.read).length
    this.countTargets.forEach((badge) => {
      badge.hidden = count === 0
      badge.textContent = count
    })
  }

  async markRead() {
    if (!this.isOpen || document.hidden || this.read === Infinity) return

    const last = this.last
    if (last <= Math.max(this.read, this.sentRead)) return

    this.read = last
    this.sentRead = last
    this.showCount()
    const body = new FormData()
    body.set("message", last)
    try {
      const response = await fetch(this.readingUrlValue, { method: "POST", body, keepalive: true, headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" } })
      if (!response.ok) throw new Error(`Reading failed with ${response.status}`)
    } catch {
      this.read = Math.min(this.read, last - 1)
      this.sentRead = 0
    }
  }

  async send(event) {
    event.preventDefault()
    if (this.sending) return

    const written = this.hasFieldTarget && event.target.contains(this.fieldTarget) ? this.fieldTarget.value : null
    if (written !== null && !written.trim()) return

    const body = new FormData(event.target, event.submitter)
    body.set("after", this.last)
    body.set("token", this.tokenFor(written ?? event.submitter?.value))
    this.sending = true
    this.dispatch("sending")
    this.panelTarget.ariaBusy = "true"
    this.problemTarget.hidden = true

    const problem = await this.post(event.target.action, body)
    this.sending = false
    this.panelTarget.ariaBusy = "false"
    if (problem) {
      this.problemTarget.textContent = problem
      this.problemTarget.hidden = false
      if (!this.isOpen) this.open()
      return
    }

    this.attempt = null
    if (written !== null && this.fieldTarget.value === written) this.fieldTarget.value = ""
  }

  tokenFor(text) {
    if (this.attempt?.text !== text) this.attempt = { text, token: `${Date.now()}-${Math.random()}` }
    return this.attempt.token
  }

  async post(url, body) {
    const list = this.listTarget
    try {
      const response = await fetch(url, { method: "POST", body, headers: { Accept: "text/html" }, signal: AbortSignal.timeout(REQUEST_TIMEOUT) })
      if (response.status === 422 || response.status === 429) return await response.text()
      if (!response.ok || response.redirected) throw new Error(`Message failed with ${response.status}`)

      const page = await response.text()
      if (this.listening && list === this.listTarget) this.receive(page)
    } catch (error) {
      window.problems?.report("Message not sent", { message: String(error) })
      return this.problemTarget.dataset.offline
    }
  }

  announce(news) {
    play("message")
    if (this.isOpen || !this.hasBehindTarget) return

    this.waiting.push(...news)
    this.showWaiting()
  }

  showWaiting() {
    clearTimeout(this.waitingTimer)
    if (this.waiting.length === 0) return
    if (this.tableIsBusy) {
      this.waitingTimer = setTimeout(() => this.showWaiting(), LOOK_AGAIN)
      return
    }

    const latest = new Map(this.waiting.filter((message) => this.idOf(message) > this.read).map((message) => [ message.dataset.position, message ]))
    this.waiting = []
    latest.forEach((message) => this.showBubble(message))
  }

  get tableIsBusy() {
    return this.element.dataset.liveTableBehindValue === "true" || Boolean(this.behindTarget.querySelector(".overlay:not([hidden], #round-result, #game-over)"))
  }

  showBubble(message) {
    const stage = this.behindTarget
    const yours = this.isYours(message)
    const seat = yours ? stage.querySelector(".handbar") : stage.querySelector(`.seat.-${message.dataset.position}`)
    if (!seat) return

    const overlay = stage.querySelector(".overlay:not([hidden])")
    const short = !overlay && !yours && stage.querySelector(".felt").clientHeight < SHORT_FELT
    stage.querySelectorAll(short ? ".chat-bubble:not(.-yours)" : overlay && !yours ? ".chat-bubble.-over:not(.-yours)" : `.chat-bubble[data-position="${message.dataset.position}"]`).forEach((bubble) => bubble.remove())

    const text = message.querySelector(".text").textContent
    const bubble = document.createElement("button")
    bubble.type = "button"
    bubble.className = "chat-bubble"
    bubble.classList.toggle("-top", short)
    bubble.classList.toggle("-over", Boolean(overlay))
    bubble.classList.toggle("-yours", yours)
    bubble.classList.toggle("-emoji", message.dataset.emoji === "true")
    bubble.dataset.action = "chat#open"
    bubble.dataset.position = message.dataset.position
    bubble.dataset.id = message.dataset.id
    const name = document.createElement("b")
    name.className = "name"
    name.dir = "auto"
    name.textContent = message.querySelector(".name").textContent
    const words = document.createElement("span")
    words.className = "text"
    words.dir = "auto"
    words.textContent = text
    bubble.append(name, words)
    stage.append(bubble)

    if (overlay) this.placeOver(bubble, overlay)
    else if (yours) this.placeAbove(bubble, seat)
    else if (short) this.placeInBar(bubble)
    else this.placeUnder(bubble, seat.querySelector(".token") || seat)
    setTimeout(() => bubble.remove(), BUBBLE_TIME + text.length * BUBBLE_TIME_PER_LETTER)
  }

  placeUnder(bubble, token) {
    const stage = this.behindTarget
    const frame = stage.getBoundingClientRect()
    const zoom = frame.width / stage.offsetWidth
    const box = token.getBoundingClientRect()
    const middle = (box.left + box.width / 2 - frame.left) / zoom
    const width = bubble.offsetWidth
    const left = Math.max(BUBBLE_MARGIN, Math.min(stage.offsetWidth - width - BUBBLE_MARGIN, middle - width / 2))
    bubble.style.left = `${left}px`
    bubble.style.top = `${(box.bottom - frame.top) / zoom + BUBBLE_GAP}px`
    bubble.style.setProperty("--tail", `${middle - left}px`)
  }

  placeAbove(bubble, handbar) {
    const stage = this.behindTarget
    bubble.style.left = `${(stage.offsetWidth - bubble.offsetWidth) / 2}px`
    const call = handbar.querySelector(".call-button")
    const right = bubble.offsetLeft + bubble.offsetWidth
    const level = call?.offsetHeight && call.offsetTop < 0 && right > call.offsetLeft && bubble.offsetLeft < call.offsetLeft + call.offsetWidth ? call.offsetTop : 0
    bubble.style.top = `${handbar.offsetTop + level - bubble.offsetHeight - BUBBLE_GAP}px`
  }

  placeOver(bubble, overlay) {
    const top = overlay.offsetTop - bubble.offsetHeight - BUBBLE_MARGIN
    const left = overlay.offsetLeft
    const right = this.behindTarget.offsetWidth - left - overlay.offsetWidth
    bubble.style.top = `${Math.max(3, top)}px`
    bubble.style[bubble.classList.contains("-yours") ? "left" : "right"] = `${bubble.classList.contains("-yours") ? left : right}px`
  }

  placeInBar(bubble) {
    const stage = this.behindTarget
    const bar = stage.querySelector(".topbar")
    const status = bar.querySelector(".status").getBoundingClientRect()
    const frame = stage.getBoundingClientRect()
    const top = bar.getBoundingClientRect()
    bubble.style.left = `${status.left - frame.left - 6}px`
    bubble.style.maxWidth = `${status.width + 6}px`
    bubble.style.top = `${status.top + status.height / 2 - frame.top - bubble.offsetHeight / 2}px`
    if (top.height < bubble.offsetHeight) bubble.style.top = `${top.top - frame.top}px`
  }

  removeBubbles() {
    this.element.querySelectorAll(".chat-bubble").forEach((bubble) => bubble.remove())
  }

  removeReadBubbles() {
    this.element.querySelectorAll(".chat-bubble:not(.-yours)").forEach((bubble) => this.idOf(bubble) <= this.read && bubble.remove())
  }
}
