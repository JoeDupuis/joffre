import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  format({ isComposing }) {
    if (isComposing) return

    const value = this.element.value.trim()
    const path = value.startsWith(location.origin) ? value.slice(location.origin.length) : value
    const link = path.match(/^\/join\/([a-z0-9]{6})\/?(?:[?#].*)?$/i)
    const code = link ? link[1] : value.replace(/[\s-]/g, "")
    if (/^[a-z0-9]{6}$/i.test(code)) this.element.value = code.toUpperCase()
  }
}
