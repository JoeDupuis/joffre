import { play } from "sounds"
import { PORTRAITS, origin, place } from "hero/portraits"
import { animate, random, wait } from "hero/motion"
import { SURPRISES } from "hero/surprises"
import { TRICKS } from "hero/tricks"

const DRAG_REACH = 8
const THROW_SPEED = 550
const TOP_SPEED = 2600
const FLIGHT = 0.95
const PULLED_FOR = 900
const LAYERS = ["hair", "surprise", "body", "lids", "hat"]

const clamp = (value, limit) => Math.max(-limit, Math.min(limit, value))

export default class HeroCard {
  constructor(slot, index, stage) {
    this.slot = slot
    this.index = index
    this.stage = stage
    this.suit = slot.dataset.suit
    this.portrait = PORTRAITS[this.suit]
    this.surprise = SURPRISES[this.suit]
    this.angle = Number(slot.dataset.angle)
    this.phase = index * 1.7
    this.rest()
  }

  rest() {
    Object.assign(this, {
      x: 0, y: 0, r: 0, vx: 0, vy: 0, vr: 0, tiltX: 0, tiltY: 0, scale: 1,
      flip: 0, turning: null, heldUntil: 0, mode: "home", landing: false, hovered: false
    })
  }

  build(layers) {
    const mover = element("div", "mover")
    const face = element("div", "face")
    const drawing = element("div", "layers")
    this.lean = element("div", "lean")
    this.bust = element("div", "bust")
    this.sheen = element("div", "sheen")
    this.glare = element("i")
    this.back = element("div", "reverse")
    this.pictures = {}

    Object.entries(layers).forEach(([name, src]) => {
      const image = element("img", name)
      image.alt = ""
      image.draggable = false
      image.src = src
      this.pictures[name] = image
    })

    this.bust.append(...LAYERS.map((name) => this.pictures[name]))
    if (this.surprise.behind) this.bust.prepend(this.pictures.surprise)
    this.lean.append(this.bust)
    drawing.append(this.pictures.backdrop, this.lean, this.pictures.front, this.pictures.badge)
    this.sheen.append(this.glare)
    face.append(drawing, this.sheen)
    mover.append(face, this.back)
    this.mover = mover
    this.face = face
    this.hat = this.pictures.hat
    this.hat.style.transformOrigin = origin(this.portrait.pivot)
    this.pictures.surprise.style.transformOrigin = origin(this.surprise.seat)
    this.bust.style.transformOrigin = origin([113, 256])
    this.pictures.badge.style.transformOrigin = origin([33, 132])
    this.turnedOver = false

    return Promise.all(Object.values(this.pictures).map((image) => image.decode()))
  }

  show() {
    this.slot.querySelector(".mover")?.remove()
    this.slot.append(this.mover)
    this.slot.classList.add("-alive")
    this.measure()
    this.draw()
    this.listen()
  }

  measure() {
    const box = this.slot.getBoundingClientRect()
    this.centerX = box.x + box.width / 2
    this.centerY = box.y + box.height / 2
  }

  middle() {
    const box = this.mover.getBoundingClientRect()
    return { x: box.x + box.width / 2, y: box.y + box.height / 2, width: box.width }
  }

  listen() {
    this.mover.addEventListener("pointerenter", (event) => {
      if (event.pointerType === "mouse" && !this.stage.grabbed) this.hovered = true
    })
    this.mover.addEventListener("pointerleave", () => this.hovered = false)
    this.mover.addEventListener("pointerdown", (event) => this.grab(event))
    this.mover.addEventListener("pointermove", (event) => this.drag(event))
    this.mover.addEventListener("pointerup", (event) => this.release(event))
    this.mover.addEventListener("pointercancel", (event) => this.release(event))
    this.mover.addEventListener("lostpointercapture", (event) => this.release(event))
  }

  grab(event) {
    if (event.button || event.ctrlKey || this.mode === "flying" || this.stage.grabbed) return

    this.stage.grabbed = this
    this.pointerId = event.pointerId
    this.start = { x: event.clientX, y: event.clientY, cardX: this.x, cardY: this.y }
    this.trail = []
    this.moved = false
    this.mover.setPointerCapture(event.pointerId)
  }

  drag(event) {
    if (!this.holds(event)) return
    if (!event.buttons) return this.release(event)

    const dx = event.clientX - this.start.x
    const dy = event.clientY - this.start.y
    if (!this.moved) {
      if (this.stage.calm || Math.hypot(dx, dy) < DRAG_REACH) return
      this.moved = true
      this.mode = "held"
      this.hovered = false
      this.slot.style.zIndex = 4
      play("lift", { buzz: true })
    }

    this.heldX = this.start.cardX + dx
    this.heldY = this.start.cardY + dy
    this.trail.push({ at: performance.now(), x: event.clientX, y: event.clientY })
    if (this.trail.length > 12) this.trail.shift()
  }

  release(event) {
    if (!this.holds(event)) return

    const letGo = event.type === "pointerup"
    this.stage.grabbed = null
    if (!this.moved) {
      if (letGo) this.perform()
      return
    }

    const { vx, vy } = this.handSpeed()
    if (letGo && Math.hypot(vx, vy) > THROW_SPEED) {
      this.throw(vx, vy)
    } else {
      this.mode = "home"
      this.landing = true
    }
  }

  holds(event) {
    return this.stage.grabbed === this && event.pointerId === this.pointerId
  }

  handSpeed() {
    const now = performance.now()
    const recent = this.trail.filter(({ at }) => now - at < 110)
    if (recent.length < 2) return { vx: 0, vy: 0 }

    const first = recent[0]
    const last = recent.at(-1)
    const seconds = Math.max(16, last.at - first.at) / 1000
    return { vx: (last.x - first.x) / seconds, vy: (last.y - first.y) / seconds }
  }

  throw(vx, vy) {
    const slowed = Math.min(1, TOP_SPEED / Math.hypot(vx, vy))
    const box = this.slot.getBoundingClientRect()
    this.measure()
    this.vx = vx * slowed
    this.vy = vy * slowed - 250
    this.vr = Math.sign(vx || 1) * random(260, 520)
    this.margin = this.slot.offsetWidth * 0.42
    this.floor = Math.min(window.innerHeight - 20, box.bottom + box.height * 0.65)
    this.flightLeft = FLIGHT
    this.mode = "flying"
    this.turnOver(0, vx > 0 ? 720 : -720, 1150)
    play("sweep")
  }

  turnOver(from, to, duration) {
    this.flip = from
    this.turning = { from, to, duration, start: performance.now() }
  }

  step(dt, now) {
    if (now < this.heldUntil) return

    if (this.mode === "flying") this.fly(dt)
    else this.settle(dt, now / 1000)
    this.look(dt, now / 1000)
  }

  settle(dt, time) {
    const held = this.mode === "held"
    const goal = held ? this.heldGoal() : this.homeGoal(time)
    const stiffness = held ? 520 : 120
    const damping = held ? 34 : 13.5

    this.vx += ((goal.x - this.x) * stiffness - this.vx * damping) * dt
    this.vy += ((goal.y - this.y) * stiffness - this.vy * damping) * dt
    this.vr += ((goal.r - this.r) * stiffness - this.vr * damping) * dt
    this.x += this.vx * dt
    this.y += this.vy * dt
    this.r += this.vr * dt
    this.scale += (goal.scale - this.scale) * Math.min(1, dt * 12)

    if (this.landing && !held && Math.hypot(this.x, this.y) < 16) this.land()
  }

  heldGoal() {
    return { x: this.heldX, y: this.heldY, r: clamp(this.vx * 0.02, 22) - this.angle, scale: 1.1 }
  }

  homeGoal(time) {
    const sway = this.stage.typing ? 0.35 : 1
    const goal = {
      x: 0,
      y: Math.sin(time * 1.1 + this.phase) * 3.2 * sway,
      r: Math.sin(time * 0.8 + this.phase * 1.3) * 1.1 * sway,
      scale: 1
    }
    const hovered = this.stage.cards.find((card) => card.hovered)

    if (this.hovered) {
      goal.y -= 16
      goal.r -= this.angle * 0.4
      goal.scale = 1.05
    } else if (hovered) {
      goal.x = Math.sign(this.index - hovered.index) * 7
    }
    return goal
  }

  fly(dt) {
    this.vy += 1500 * dt
    this.x += this.vx * dt
    this.y += this.vy * dt
    this.r += this.vr * dt

    const x = this.centerX + this.x
    const y = this.centerY + this.y
    let hit = false

    if ((x < this.margin && this.vx < 0) || (x > window.innerWidth - this.margin && this.vx > 0)) {
      this.vx *= -0.72
      this.vr *= -0.8
      hit = true
    }
    if (y < this.margin && this.vy < 0) {
      this.vy *= -0.6
      hit = true
    }
    if (y > this.floor && this.vy > 0) {
      this.y = this.floor - this.centerY
      this.vy *= -0.55
      this.vx *= 0.8
      hit = true
    }
    if (hit && Math.hypot(this.vx, this.vy) > 260) play("card")

    this.flightLeft -= dt
    if (this.flightLeft < 0) {
      this.mode = "home"
      this.landing = true
      this.r = ((this.r + 180) % 360 + 360) % 360 - 180
    }
  }

  land() {
    this.landing = false
    this.lower()
    play("card", { buzz: true })
    this.stage.cards.filter((card) => Math.abs(card.index - this.index) === 1).forEach((neighbour) => {
      const side = neighbour.index - this.index
      neighbour.vx += side * 130
      neighbour.vr += side * 60
    })
  }

  lower() {
    if (!this.busy && !this.landing && this.mode === "home") this.slot.style.zIndex = ""
  }

  look(dt, time) {
    const { mouse, typing } = this.stage
    let tiltX = Math.sin(time * 0.7 + this.phase) * 4
    let tiltY = Math.sin(time * 0.9 + this.phase * 0.8) * 7

    if (mouse) {
      tiltX = clamp((this.centerY - mouse.y) * 0.045, 13)
      tiltY = clamp((mouse.x - this.centerX) * 0.04, 17)
    }
    if (typing) {
      tiltX *= 0.4
      tiltY *= 0.4
    }
    this.tiltX += (tiltX - this.tiltX) * Math.min(1, dt * 7)
    this.tiltY += (tiltY - this.tiltY) * Math.min(1, dt * 7)
  }

  draw() {
    this.advanceTurn()
    const flat = this.tiltY + this.flip
    const turnedOver = Math.cos(flat * Math.PI / 180) < 0

    this.mover.style.transform = `rotate(${-this.angle}deg) translate(${this.x.toFixed(2)}px, ${this.y.toFixed(2)}px) ` +
      `rotate(${(this.angle + this.r).toFixed(2)}deg) perspective(700px) rotateX(${this.tiltX.toFixed(2)}deg) ` +
      `rotateY(${flat.toFixed(2)}deg) scale(${this.scale.toFixed(3)})`
    this.lean.style.transform = place(this.tiltY * 0.34, Math.max(0, this.tiltX * -0.12), this.tiltY * 0.05)
    this.glare.style.transform = `translateX(${(this.tiltY * 3.2).toFixed(1)}%)`
    this.sheen.style.opacity = Math.min(1, Math.abs(this.tiltY) / 14).toFixed(2)

    if (turnedOver !== this.turnedOver) {
      this.turnedOver = turnedOver
      this.mover.classList.toggle("-over", turnedOver)
    }
  }

  advanceTurn() {
    if (!this.turning) return

    const { from, to, duration, start } = this.turning
    const progress = Math.min(1, (performance.now() - start) / duration)
    this.flip = from + (to - from) * (1 - (1 - progress) ** 3)
    if (progress === 1) {
      this.turning = null
      this.flip = 0
    }
  }

  async deal(from, delay) {
    this.rest()
    this.x = from.x - this.centerX
    this.y = from.y - this.centerY
    this.r = -this.angle - 30
    this.vy = 500
    this.flip = 180
    this.landing = true
    this.heldUntil = performance.now() + delay
    this.draw()
    await wait(delay + 170)
    this.turnOver(180, 0, 480)
  }

  async perform() {
    if (this.busy) return

    this.busy = true
    if (this.stage.calm) {
      play("lift", { buzz: true })
      this.pullHat(true)
      await wait(PULLED_FOR)
      this.pullHat(this.stage.hiding)
    } else {
      await this.uncover(() => TRICKS[this.suit](this))
    }
    this.busy = false
    this.lower()
    this.stage.performed(this)
  }

  async uncover(act) {
    const hidden = [this.pictures.hair, this.pictures.surprise]
    hidden.forEach((picture) => picture.classList.add("-shown"))
    this.slot.style.zIndex = 3
    await act()
    hidden.forEach((picture) => picture.classList.remove("-shown"))
  }

  popUp(from, until, duration) {
    const tucked = { transform: "scale(0.9, 0.15)" }
    const span = until - from
    return animate(this.pictures.surprise, [
      tucked,
      { ...tucked, offset: from, easing: "ease-out" },
      { transform: "scale(0.94, 1.14)", offset: from + span * 0.16, easing: "ease-in-out" },
      { transform: "scale(1.04, 0.95)", offset: from + span * 0.27, easing: "ease-in-out" },
      { transform: "none", offset: from + span * 0.36 },
      { transform: "rotate(-5deg)", offset: from + span * 0.5, easing: "ease-in-out" },
      { transform: "rotate(5deg)", offset: from + span * 0.68, easing: "ease-in-out" },
      { transform: "none", offset: from + span * 0.84, easing: "ease-in" },
      { ...tucked, offset: until },
      tucked
    ], duration)
  }

  async tossHat() {
    if (this.busy) return

    this.busy = true
    await wait(this.index * 90)
    const side = this.index < 2 ? -1 : 1
    this.vy -= 380
    await this.uncover(() => {
      this.popUp(0.05, 0.86, 1700)
      return animate(this.hat, [
        { transform: place(0, 0), easing: "cubic-bezier(.1, .6, .4, 1)" },
        { transform: place(side * 14, -170, side * 200), offset: 0.45, easing: "cubic-bezier(.6, 0, .9, .5)" },
        { transform: place(0, 4, side * 360), offset: 0.9 },
        { transform: place(0, 0, side * 360) }
      ], 1700)
    })
    this.busy = false
    this.lower()
    play("card")
  }

  pullHat(down) {
    const [x, y, turn] = this.portrait.pulledDown
    this.hat.style.translate = down ? `${x / 2.6}% ${y / 3.7}%` : ""
    this.hat.style.rotate = down ? `${turn}deg` : ""
  }

  async blink() {
    const frames = [{ opacity: 0 }, { opacity: 1, offset: 0.2 }, { opacity: 1, offset: 0.75 }, { opacity: 0 }]
    await animate(this.pictures.lids, frames, 170)
    if (Math.random() > 0.25) return

    await wait(90)
    await animate(this.pictures.lids, frames, 170)
  }
}

function element(tag, className = "") {
  const node = document.createElement(tag)
  node.className = className
  return node
}
