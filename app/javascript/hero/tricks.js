import { play } from "sounds"
import { place } from "hero/portraits"
import { animate, wait } from "hero/motion"

const SPRING = "cubic-bezier(.3, 1.6, .5, 1)"
const RISE = "cubic-bezier(.2, .8, .3, 1)"
const FALL = "cubic-bezier(.6, 0, .9, .4)"
const STILL = { transform: place(0, 0) }

export const TRICKS = { red: tipHat, brown: dropHelmet, blue: tossCrown, green: shiver }

async function tipHat(card) {
  play("lift", { buzz: true })
  card.vy -= 260
  animate(card.bust, [
    STILL,
    { transform: place(-4, 3, -4), offset: 0.3 },
    { transform: place(-4, 3, -4), offset: 0.7 },
    STILL
  ], 1500, "ease-in-out")
  const tipped = animate(card.hat, [
    { ...STILL, easing: RISE },
    { transform: place(8, -42, 26), offset: 0.28 },
    { transform: place(8, -38, 21), offset: 0.45 },
    { transform: place(8, -42, 26), offset: 0.62, easing: FALL },
    { transform: place(0, 2, -3), offset: 0.86 },
    STILL
  ], 1500)

  await wait(330)
  play("bid")
  burst(card, { left: 0.28, up: 0.05, count: 26, power: 460 })
  animate(card.pictures.badge, [
    { transform: "scale(1)" },
    { transform: "scale(1.75) rotate(-14deg)", offset: 0.3 },
    { transform: "scale(1.5) rotate(10deg)", offset: 0.6 },
    { transform: "scale(1)" }
  ], 900, "ease-out")
  await tipped
  play("card")
}

async function dropHelmet(card) {
  play("lift", { buzz: true })
  const dropped = animate(card.hat, [
    { ...STILL, easing: RISE },
    { transform: place(-1, -34, -6), offset: 0.16, easing: FALL },
    { transform: place(1, 16, 5), offset: 0.28 },
    { transform: place(1, 12, 3), offset: 0.34 },
    { transform: place(1, 15, 4), offset: 0.4 },
    { transform: place(1, 15, 4), offset: 0.72, easing: SPRING },
    STILL
  ], 2100)

  await wait(580)
  play("pass", { buzz: true })
  card.vy += 420
  card.vr -= 60
  card.stage.cards.filter((other) => other !== card).forEach((other) => other.vy -= 90)
  burst(card, { left: 0.28, up: 0, count: 14, power: 280 })
  animate(card.bust, [
    STILL,
    { transform: place(0, 7), offset: 0.1 },
    { transform: place(-4, 3, -3), offset: 0.25 },
    { transform: place(4, 3, 3), offset: 0.42 },
    { transform: place(-3, 2, -2), offset: 0.58 },
    STILL
  ], 1100)
  animate(card.pictures.badge, [
    { transform: "none" },
    { transform: "translateY(14%) rotate(28deg) scale(1.3)", offset: 0.35 },
    { transform: "translateY(12%) rotate(22deg) scale(1.3)", offset: 0.75 },
    { transform: "none" }
  ], 1450, "ease-in-out")
  await dropped
}

async function tossCrown(card) {
  play("lift", { buzz: true })
  card.vy -= 200
  animate(card.bust, [
    STILL,
    { transform: place(0, 5), offset: 0.08 },
    { transform: place(2, 0, 3), offset: 0.25 },
    { transform: place(2, 0, 3), offset: 0.72 },
    { transform: place(0, 6), offset: 0.8 },
    STILL
  ], 1500, "ease-in-out")
  const caught = animate(card.hat, [
    STILL,
    { transform: place(0, 5), offset: 0.08, easing: "cubic-bezier(.1, .6, .4, 1)" },
    { transform: place(0, -150, 400, 1.15), offset: 0.42, easing: "cubic-bezier(.6, 0, .9, .5)" },
    { transform: place(0, 4, 720), offset: 0.8 },
    { transform: place(0, -9, 720), offset: 0.88 },
    { transform: place(0, 0, 720) }
  ], 1500)

  await wait(560)
  burst(card, { left: 0, up: 1.1, count: 22, power: 340 })
  await wait(630)
  play("card")
  await caught
}

async function shiver(card) {
  const { x, y, width } = card.middle()
  play("sweep")
  card.stage.shower.snow(x, y, width)

  await wait(420)
  const shakes = Array.from({ length: 21 }, (_, i) => ({ transform: place(i % 2 ? 1.7 : -1.7, 2) }))
  animate(card.bust, [STILL, ...shakes, STILL], 1500)
  await animate(card.hat, [
    STILL,
    { transform: place(0, 18, 2), offset: 0.18 },
    { transform: place(0, 18, 2), offset: 0.7, easing: SPRING },
    STILL
  ], 1900, "ease-in-out")
}

function burst(card, { left, up, count, power }) {
  const { x, y, width } = card.middle()
  card.stage.shower.burst(x - width * left, y - width * up, {
    shape: card.suit, colors: card.portrait.colors, count, power
  })
}
