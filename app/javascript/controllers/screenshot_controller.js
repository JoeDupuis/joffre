import { Controller } from "@hotwired/stimulus"

const READABLE = [ "image/png", "image/jpeg", "image/webp" ]
const LONGEST_SIDE = 2000

export default class extends Controller {
  static targets = [ "field", "add", "change", "chosen", "preview", "problem" ]
  static values = { limit: Number, unreadable: String }

  connect() {
    if (this.fieldTarget.files.length) this.choose()
  }

  disconnect() {
    URL.revokeObjectURL(this.url)
  }

  async choose() {
    const file = this.fieldTarget.files[0]
    this.problemTarget.hidden = true
    if (!file) return this.show(null)

    this.show(file)
    try {
      await this.previewTarget.decode()
      if (!this.sendable(file)) await this.convert(file)
    } catch {
      if (this.fieldTarget.files[0] !== file) return

      this.remove()
      this.problemTarget.textContent = this.unreadableValue
      this.problemTarget.hidden = false
    }
  }

  sendable(file) {
    return READABLE.includes(file.type) && file.size <= this.limitValue
  }

  async convert(file) {
    const { naturalWidth: width, naturalHeight: height } = this.previewTarget
    const ratio = Math.min(1, LONGEST_SIDE / Math.max(width, height))
    const canvas = document.createElement("canvas")
    canvas.width = Math.round(width * ratio)
    canvas.height = Math.round(height * ratio)
    const context = canvas.getContext("2d")
    context.fillStyle = "#fff"
    context.fillRect(0, 0, canvas.width, canvas.height)
    context.imageSmoothingQuality = "high"
    context.drawImage(this.previewTarget, 0, 0, canvas.width, canvas.height)
    const blob = await new Promise((resolve, reject) => {
      canvas.toBlob((blob) => blob ? resolve(blob) : reject(new Error("No picture")), "image/jpeg", 0.9)
    })
    if (this.fieldTarget.files[0] !== file) return

    const files = new DataTransfer()
    files.items.add(new File([ blob ], "screenshot.jpg", { type: "image/jpeg" }))
    this.fieldTarget.files = files.files
  }

  remove() {
    this.fieldTarget.value = ""
    this.problemTarget.hidden = true
    this.show(null)
  }

  show(file) {
    URL.revokeObjectURL(this.url)
    this.url = file && URL.createObjectURL(file)
    if (file) this.previewTarget.src = this.url
    else this.previewTarget.removeAttribute("src")
    this.chosenTarget.hidden = this.changeTarget.hidden = !file
    this.addTarget.hidden = !!file
  }
}
