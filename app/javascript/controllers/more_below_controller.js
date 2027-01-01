import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.observer = new ResizeObserver(() => this.update())
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer.disconnect()
  }

  update() {
    const { scrollHeight, scrollTop, clientHeight } = this.element
    this.element.classList.toggle("-more", scrollHeight - scrollTop - clientHeight > 2)
  }
}
