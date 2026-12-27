import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [ "dialog", "image", "name" ]

  open({ params }) {
    this.imageTarget.src = params.src
    this.nameTarget.textContent = params.name
    this.dialogTarget.showModal()
  }

  close() {
    this.dialogTarget.close()
  }
}
