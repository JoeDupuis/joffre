import { play } from "sounds"
import { random } from "hero/motion"

const WIDTH = 200
const HEIGHT = 300
const TAP_GAP = 75

const drawn = {}

export default class Shower {
  constructor(canvas, { faces, back }) {
    this.canvas = canvas
    this.pen = canvas.getContext("2d")
    this.sources = { faces, back }
    this.pieces = []
    this.falling = []
    this.lastTap = 0
  }

  prepare() {
    const { faces, back } = this.sources
    return this.ready ||= Promise.all([drawBack(back), ...faces.map(drawFace)]).then(([backDrawing, ...faceDrawings]) => {
      this.back = backDrawing
      this.faces = faceDrawings
    }).catch((error) => {
      this.ready = null
      throw error
    })
  }

  burst(x, y, { shape, colors, count, power }) {
    for (let i = 0; i < count; i++) {
      const angle = random(-Math.PI, 0)
      const speed = random(0.35, 1) * power
      this.pieces.push({
        x, y, shape,
        vx: Math.cos(angle) * speed,
        vy: Math.sin(angle) * speed - 80,
        turn: random(0, 6),
        spin: random(-9, 9),
        size: random(3.5, 8),
        color: colors[i % colors.length],
        life: random(0.8, 1.3),
        gravity: 900
      })
    }
  }

  snow(x, y, width) {
    for (let i = 0; i < 70; i++) {
      this.pieces.push({
        x: x + random(-0.85, 0.85) * width,
        y: y - width * random(0.7, 1.5),
        shape: "green",
        vx: random(-20, 8),
        vy: random(60, 130),
        turn: random(0, 6),
        spin: 0,
        size: random(1.4, 3.9),
        color: "#ffffff",
        life: random(1.2, 2.5),
        gravity: 22,
        drifting: true
      })
    }
  }

  async spill({ from, floor, width }) {
    await this.prepare()

    const deck = [...this.faces].sort(() => Math.random() - 0.5)
    deck.forEach((face, i) => this.falling.push({
      face, floor, width,
      height: width * 1.5,
      wait: i * 0.045,
      x: from.x + from.width * random(0.15, 0.85),
      y: from.y + from.height * 0.5,
      vx: random(-1, 1) * Math.min(620, window.innerWidth * 0.75),
      vy: random(-900, -380),
      turn: random(-1, 1),
      spin: random(-6, 6),
      flip: random(0, 6),
      flipping: random(-9, 9),
      hops: Math.random() < 0.5 ? 1 : 2
    }))
  }

  step(dt) {
    const busy = this.pieces.length > 0 || this.falling.length > 0
    if (!busy && !this.dirty) return

    this.clear()
    this.falling.forEach((card) => this.drop(card, dt))
    this.falling = this.falling.filter((card) => card.y < window.innerHeight + card.height)
    this.pieces.forEach((piece) => this.fly(piece, dt))
    this.pieces = this.pieces.filter((piece) => piece.life > 0)
    this.dirty = busy
  }

  empty() {
    this.pieces = []
    this.falling = []
    this.clear()
  }

  clear() {
    const ratio = Math.min(2, window.devicePixelRatio || 1)
    const width = Math.round(window.innerWidth * ratio)
    const height = Math.round(window.innerHeight * ratio)
    if (this.canvas.width !== width || this.canvas.height !== height) Object.assign(this.canvas, { width, height })
    this.pen.setTransform(ratio, 0, 0, ratio, 0, 0)
    this.pen.clearRect(0, 0, window.innerWidth, window.innerHeight)
  }

  drop(card, dt) {
    card.wait -= dt
    if (card.wait > 0) return

    card.vy += 1900 * dt
    card.x += card.vx * dt
    card.y += card.vy * dt
    card.turn += card.spin * dt
    card.flip += card.flipping * dt

    if (card.y + card.height / 2 > card.floor && card.vy > 0 && card.hops > 0) {
      card.y = card.floor - card.height / 2
      card.vy *= -random(0.5, 0.66)
      card.hops--
      this.tap()
    }

    const facing = Math.cos(card.flip)
    this.pen.save()
    this.pen.translate(card.x, card.y)
    this.pen.rotate(card.turn)
    this.pen.scale(Math.max(0.03, Math.abs(facing)), 1)
    this.pen.drawImage(facing > 0 ? card.face : this.back, -card.width / 2, -card.height / 2, card.width, card.height)
    this.pen.restore()
  }

  tap() {
    const now = performance.now()
    if (now - this.lastTap < TAP_GAP) return

    this.lastTap = now
    play("card")
  }

  fly(piece, dt) {
    piece.life -= dt
    piece.vy += piece.gravity * dt
    piece.x += piece.vx * dt + (piece.drifting ? Math.sin(piece.life * 4 + piece.turn) * 0.5 : 0)
    piece.y += piece.vy * dt
    piece.turn += piece.spin * dt

    this.pen.save()
    this.pen.globalAlpha = Math.max(0, Math.min(1, piece.life * 3))
    this.pen.translate(piece.x, piece.y)
    this.pen.rotate(piece.turn)
    this.pen.fillStyle = piece.color
    this.trace(piece.shape, piece.size)
    this.pen.fill()
    this.pen.restore()
  }

  trace(shape, size) {
    const corners = {
      blue: [[0, -1], [1, 0.8], [-1, 0.8]],
      red: [[0, -1.2], [1, 0], [0, 1.2], [-1, 0]],
      brown: [[-0.85, -0.85], [0.85, -0.85], [0.85, 0.85], [-0.85, 0.85]]
    }[shape]

    this.pen.beginPath()
    if (corners) corners.forEach(([x, y]) => this.pen.lineTo(x * size, y * size))
    else this.pen.arc(0, 0, size, 0, Math.PI * 2)
    this.pen.closePath()
  }
}

function drawFace(src) {
  return drawn[src] ||= loadImage(src).then((image) => {
    const { canvas, pen } = blankCard()
    pen.drawImage(image, 0, 0, WIDTH, HEIGHT)
    return canvas
  }).catch((error) => forget(src, error))
}

function drawBack(src) {
  return drawn[src] ||= loadImage(src).then((image) => {
    const { canvas, pen } = blankCard()
    pen.beginPath()
    pen.roundRect(0, 0, WIDTH, HEIGHT, 13)
    pen.clip()
    pen.fillStyle = pen.createPattern(image, "repeat")
    pen.fill()
    pen.strokeStyle = "#fffcf3"
    pen.lineWidth = 18
    pen.stroke()
    return canvas
  }).catch((error) => forget(src, error))
}

function forget(src, error) {
  delete drawn[src]
  throw error
}

function blankCard() {
  const canvas = document.createElement("canvas")
  canvas.width = WIDTH
  canvas.height = HEIGHT
  return { canvas, pen: canvas.getContext("2d") }
}

async function loadImage(src) {
  const image = new Image()
  image.src = src
  await image.decode()
  return image
}
