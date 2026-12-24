import { Controller } from "@hotwired/stimulus"
import { canMakePasskeys, canUsePasskeys } from "passkey_browser"

export default class extends Controller {
  static targets = ["offer", "missing"]
  static values = { submit: Boolean }

  async connect() {
    const [ usable, makeable ] = await Promise.all([ canUsePasskeys(), canMakePasskeys() ])
    this.missingTargets.forEach((element) => { element.hidden = usable })
    this.offerTargets.forEach((element) => { element.value = makeable ? "1" : "" })
    if (this.submitValue && this.element.isConnected) this.element.requestSubmit()
  }
}
