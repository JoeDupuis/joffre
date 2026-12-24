import { Controller } from "@hotwired/stimulus"
import { startAt, supported } from "call"

const GAME_PAGE = /^\/games\/\d+$/

export default class extends Controller {
  static targets = ["option", "choice"]

  connect() {
    this.optionTarget.hidden = !supported
  }

  created({ detail }) {
    if (!supported || !detail.success || !this.choiceTarget.checked) return

    const { pathname } = new URL(detail.fetchResponse.response.url)
    if (GAME_PAGE.test(pathname)) startAt(pathname)
  }
}
