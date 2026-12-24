import { Controller } from "@hotwired/stimulus"

const OUTPUT = 512

export default class extends Controller {
  static targets = ["chooser", "field", "preview", "label", "problem", "dialog", "stage", "picture", "zoom"]
  static values = { submit: Boolean, changeLabel: String, unreadable: String, unsent: String }

  initialize() {
    this.pointers = new Map()
    this.saved = { src: this.previewTarget.getAttribute("src"), label: this.labelTarget.textContent }
  }

  disconnect() {
    if (this.dialogTarget.open) this.dialogTarget.close()
    this.forget()
    URL.revokeObjectURL(this.previewUrl)
  }

  async open() {
    const file = this.chooserTarget.files[0]
    this.chooserTarget.value = ""
    if (!file) return

    this.problemTarget.hidden = true
    this.forget()
    this.url = URL.createObjectURL(file)
    this.pictureTarget.src = this.url
    try {
      await this.pictureTarget.decode()
    } catch {
      this.complain(this.unreadableValue)
      return
    }
    if (!this.element.isConnected || this.dialogTarget.open) return

    this.dialogTarget.showModal()
    this.start()
  }

  start() {
    const { naturalWidth: width, naturalHeight: height } = this.pictureTarget
    this.pointers.clear()
    this.zoomTarget.value = 1
    this.scale = 1
    this.center = { x: width / 2, y: height > width ? Math.max(width / 2, height * 0.4) : height / 2 }
    this.draw()
  }

  get size() {
    return this.stageTarget.clientWidth
  }

  get shortest() {
    return Math.min(this.pictureTarget.naturalWidth, this.pictureTarget.naturalHeight)
  }

  get ratio() {
    return this.size / this.shortest * this.scale
  }

  draw() {
    const { naturalWidth: width, naturalHeight: height } = this.pictureTarget
    const half = this.shortest / this.scale / 2
    this.center.x = Math.min(Math.max(this.center.x, half), width - half)
    this.center.y = Math.min(Math.max(this.center.y, half), height - half)

    const { ratio, size } = this
    Object.assign(this.pictureTarget.style, {
      width: `${width * ratio}px`,
      height: `${height * ratio}px`,
      transform: `translate(${size / 2 - this.center.x * ratio}px, ${size / 2 - this.center.y * ratio}px)`
    })
  }

  resize() {
    if (this.dialogTarget.open) this.draw()
  }

  zoom() {
    this.zoomTo(Number(this.zoomTarget.value))
  }

  zoomTo(scale) {
    this.scale = Math.min(Math.max(scale, 1), Number(this.zoomTarget.max))
    this.zoomTarget.value = this.scale
    this.draw()
  }

  wheel(event) {
    event.preventDefault()
    this.zoomTo(this.scale * Math.exp(-event.deltaY / 400))
  }

  grab(event) {
    if (this.pointers.size === 2) return

    this.stageTarget.setPointerCapture(event.pointerId)
    this.pointers.set(event.pointerId, { x: event.clientX, y: event.clientY })
  }

  drag(event) {
    const before = this.pointers.get(event.pointerId)
    if (!before) return

    const spread = this.spread
    const now = { x: event.clientX, y: event.clientY }
    this.pointers.set(event.pointerId, now)
    this.center.x -= (now.x - before.x) / this.ratio / this.pointers.size
    this.center.y -= (now.y - before.y) / this.ratio / this.pointers.size
    if (spread) this.zoomTo(this.scale * this.spread / spread)
    else this.draw()
  }

  release(event) {
    this.pointers.delete(event.pointerId)
  }

  get spread() {
    if (this.pointers.size < 2) return 0

    const [ a, b ] = this.pointers.values()
    return Math.hypot(a.x - b.x, a.y - b.y)
  }

  async use() {
    if (this.working) return

    this.working = true
    try {
      const blob = await this.crop()
      const files = new DataTransfer()
      files.items.add(new File([ blob ], "photo.jpg", { type: "image/jpeg" }))
      this.fieldTarget.files = files.files
      this.show(blob)
      this.dialogTarget.close()
      if (this.submitValue) this.fieldTarget.form.requestSubmit()
    } catch {
      this.dialogTarget.close()
      this.complain(this.unreadableValue)
    } finally {
      this.working = false
    }
  }

  crop() {
    const canvas = document.createElement("canvas")
    canvas.width = canvas.height = OUTPUT
    const context = canvas.getContext("2d")
    const side = this.shortest / this.scale
    context.fillStyle = "#fff"
    context.fillRect(0, 0, OUTPUT, OUTPUT)
    context.imageSmoothingQuality = "high"
    context.drawImage(this.pictureTarget, this.center.x - side / 2, this.center.y - side / 2, side, side, 0, 0, OUTPUT, OUTPUT)
    return new Promise((resolve, reject) => {
      canvas.toBlob((blob) => blob ? resolve(blob) : reject(new Error("No picture")), "image/jpeg", 0.9)
    })
  }

  submitted({ target, detail: { success } }) {
    if (success || !this.submitValue || target !== this.fieldTarget.form) return

    this.previewTarget.hidden = !this.saved.src
    if (this.saved.src) this.previewTarget.src = this.saved.src
    else this.previewTarget.removeAttribute("src")
    this.labelTarget.textContent = this.saved.label
    this.complain(this.unsentValue)
  }

  complain(text) {
    this.problemTarget.textContent = text
    this.problemTarget.hidden = false
  }

  show(blob) {
    URL.revokeObjectURL(this.previewUrl)
    this.previewUrl = URL.createObjectURL(blob)
    this.previewTarget.src = this.previewUrl
    this.previewTarget.hidden = false
    this.labelTarget.textContent = this.changeLabelValue
  }

  cancel() {
    this.dialogTarget.close()
  }

  closed() {
    this.forget()
  }

  forget() {
    if (!this.url) return

    URL.revokeObjectURL(this.url)
    this.url = null
    this.pictureTarget.removeAttribute("src")
  }
}
