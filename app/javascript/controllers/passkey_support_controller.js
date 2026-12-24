import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["offer", "missing"]

  async connect() {
    this.missingTargets.forEach((element) => { element.hidden = Boolean(window.PublicKeyCredential) })

    const available = await window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable?.().catch(() => false)
    this.offerTargets.forEach((element) => { element.value = available ? "1" : "" })
  }
}
