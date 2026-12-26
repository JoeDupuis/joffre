import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    const date = new Date(this.element.dateTime)
    const today = new Date()
    const locale = document.documentElement.lang === "fr" ? "fr-CA" : "en-CA"
    const sameDay = date.toDateString() === today.toDateString()
    const year = date.getFullYear() === today.getFullYear() ? undefined : "numeric"
    const format = sameDay ? { timeStyle: "short" } : { day: "numeric", month: "short", year }
    this.element.textContent = date.toLocaleString(locale, format)
    this.element.title = date.toLocaleString(locale, { dateStyle: "long", timeStyle: "short" })
  }
}
