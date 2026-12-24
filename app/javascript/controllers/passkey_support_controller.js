import { Controller } from "@hotwired/stimulus"
import { canUsePasskeys } from "passkey_browser"

export default class extends Controller {
  static targets = ["offer", "missing"]

  async connect() {
    this.missingTargets.forEach((element) => { element.hidden = canUsePasskeys() })

    const available = canUsePasskeys() && await window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable?.().catch(() => false)
    this.offerTargets.forEach((element) => { element.value = available ? "1" : "" })
  }
}
