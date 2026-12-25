import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

const plain = (text) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase()

export default class extends Controller {
  static targets = [ "search", "group", "switch", "to", "row", "tick", "all", "count", "hiddenNote", "hiddenCount", "clear", "submit", "heading", "body", "nobody" ]

  connect() {
    this.column = this.headingTargets.findIndex((heading) => heading.ariaSort)
    this.descending = false
    this.restore()
  }

  restore() {
    this.arrange()
    this.filter()
  }

  stay(event) {
    event.preventDefault()
  }

  filter() {
    const words = plain(this.searchTarget.value).split(/\s+/).filter(Boolean)
    const group = this.groupTarget.value
    const feature = this.switchTarget.value

    this.rowTargets.forEach((row) => {
      const text = plain(row.dataset.search)
      const groups = row.dataset.groups.split(" ").filter(Boolean)
      row.hidden = !words.every((word) => text.includes(word)) ||
        (group === "none" ? groups.length > 0 : group !== "" && !groups.includes(group)) ||
        (feature !== "" && !row.dataset.switches.split(" ").includes(feature))
    })
    this.nobodyTarget.hidden = this.rowTargets.some((row) => !row.hidden)
    this.lastTicked = null
    this.remember()
    this.recount()
  }

  remember() {
    const url = new URL(window.location.href)
    const kept = { group: this.groupTarget.value, switch: this.switchTarget.value, to: this.toTarget.value }
    Object.entries(kept).forEach(([ name, value ]) => value ? url.searchParams.set(name, value) : url.searchParams.delete(name))
    if (url.href !== window.location.href) Turbo.session.history.replace(url)
    this.recount()
  }

  tick(event) {
    const box = event.currentTarget
    if (event.shiftKey && this.lastTicked) {
      const shown = this.shownTicks
      const [ from, to ] = [ shown.indexOf(this.lastTicked), shown.indexOf(box) ].sort((a, b) => a - b)
      if (from >= 0) shown.slice(from, to + 1).forEach((other) => { other.checked = box.checked })
    }
    this.lastTicked = box
    this.recount()
  }

  toggleAll() {
    this.shownTicks.forEach((box) => { box.checked = this.allTarget.checked })
    this.recount()
  }

  clear() {
    this.tickTargets.forEach((box) => { box.checked = false })
    this.recount()
    this.searchTarget.focus()
  }

  recount() {
    const ticked = this.tickTargets.filter((box) => box.checked)
    const shown = this.shownTicks
    const shownTicked = shown.filter((box) => box.checked)
    const hidden = ticked.length - shownTicked.length

    this.countTarget.textContent = ticked.length
    this.hiddenCountTarget.textContent = hidden
    this.hiddenNoteTarget.hidden = hidden === 0
    this.clearTarget.hidden = ticked.length === 0
    this.submitTargets.forEach((button) => { button.disabled = ticked.length === 0 || !this.toTarget.value })
    this.allTarget.checked = shown.length > 0 && shownTicked.length === shown.length
    this.allTarget.indeterminate = shownTicked.length > 0 && shownTicked.length < shown.length
  }

  sort(event) {
    const column = this.headingTargets.indexOf(event.currentTarget.closest("th"))
    this.descending = column === this.column && !this.descending
    this.column = column
    this.arrange()
  }

  arrange() {
    this.headingTargets.forEach((heading, index) => {
      if (index === this.column) heading.ariaSort = this.descending ? "descending" : "ascending"
      else heading.removeAttribute("aria-sort")
    })
    const compare = new Intl.Collator(document.documentElement.lang, { numeric: true, sensitivity: "base" }).compare
    const value = (row) => row.cells[this.column + 1].dataset.value
    const rows = this.rowTargets.sort((a, b) => compare(value(a), value(b)) * (this.descending ? -1 : 1))
    this.bodyTarget.append(...rows)
    this.lastTicked = null
  }

  get shownTicks() {
    return this.tickTargets.filter((box) => !box.closest("tr").hidden)
  }
}
