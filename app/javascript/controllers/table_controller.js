import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["menu"]

  connect() {
    this.preserve = this.preserve.bind(this)
    document.addEventListener("turbo:before-morph-element", this.preserve)
    this.stage = this.element.querySelector(".stage")
    this.overlays = new MutationObserver((changes) => {
      if (changes.some(({ target }) => target.matches(".stage, #table-results, .overlay"))) this.syncOverlay()
    })
    this.overlays.observe(this.stage, { childList: true, attributes: true, attributeFilter: ["hidden"], subtree: true })
    this.syncOverlay()
  }

  disconnect() {
    this.overlays.disconnect()
    document.removeEventListener("turbo:before-morph-element", this.preserve)
  }

  syncOverlay() {
    const menuOpen = this.hasMenuTarget && !this.menuTarget.hidden
    const result = this.stage.querySelector("#table-results > .overlay:not([hidden])")
    for (const child of this.stage.children) {
      if (child.matches(".topbar, .felt, .handbar")) child.inert = menuOpen || Boolean(result)
      if (child.id === "table-results") child.inert = menuOpen
    }

    if (!menuOpen && result && result !== this.result && !this.stage.inert) {
      result.querySelector(".title")?.focus({ preventScroll: true })
    }
    this.result = menuOpen ? null : result
  }

  openNote({ currentTarget }) {
    const note = document.getElementById(currentTarget.getAttribute("aria-controls"))
    note?.showModal()
  }

  dismissNote({ currentTarget, target, clientX, clientY }) {
    if (target !== currentTarget) return
    const { left, top, right, bottom } = currentTarget.getBoundingClientRect()
    if (clientX < left || clientX > right || clientY < top || clientY > bottom) currentTarget.close()
  }

  openMenu() {
    if (!this.hasMenuTarget) return

    this.menuTarget.hidden = false
    this.menuTarget.querySelector("[data-action='table#closeMenu']")?.focus()
  }

  closeMenu() {
    if (!this.hasMenuTarget || this.menuTarget.hidden) return

    this.menuTarget.hidden = true
    this.syncOverlay()
    if (!this.result) this.stage.querySelector("[data-action='table#openMenu']")?.focus({ preventScroll: true })
  }

  preserve(event) {
    const { newElement } = event.detail
    if (event.target.parentElement === this.stage && event.target.inert && newElement) newElement.inert = true
    if (event.target.matches?.("dialog.table-note[open]") && newElement?.id === event.target.id) newElement.open = true
    if (!this.hasMenuTarget || event.target !== this.menuTarget) return
    if (newElement?.dataset.tableTarget !== "menu") return

    newElement.hidden = this.menuTarget.hidden
  }
}
