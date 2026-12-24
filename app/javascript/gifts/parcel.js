import { RIBBONS } from "gifts/drawing"

export const PARCEL_TIME = 1350
const TIED = 0.62

export function sendParcel(layer, cards, pile, goal) {
  const parcel = document.createElement("div")
  const { offsetWidth: width, offsetHeight: height } = cards.at(-1).card
  parcel.className = "gift-parcel"
  parcel.innerHTML = RIBBONS
  Object.assign(parcel.style, { width: `${width}px`, height: `${height}px`, left: `${pile.x - width / 2}px`, top: `${pile.y - height / 2}px` })

  layer.append(parcel)

  const timing = { duration: PARCEL_TIME, fill: "both" }
  const gathered = cards.map(({ copy, x, y }, index) => {
    Object.assign(copy.style, { left: 0, top: 0 })
    parcel.insertBefore(copy, parcel.children[index])
    const turn = `rotate(${index * 3 - 4}deg)`
    return copy.animate([
      { transform: `translate(${x - pile.x}px, ${y - pile.y}px)`, easing: "ease-out" },
      { transform: turn, offset: 0.2 },
      { transform: turn }
    ], timing)
  })

  const appear = (selector, hidden, from, to) => parcel.querySelector(selector).animate([
    { transform: hidden, opacity: 0 },
    { transform: hidden, opacity: 1, offset: from, easing: "ease-out" },
    { transform: "none", opacity: 1, offset: to },
    { transform: "none", opacity: 1 }
  ], timing)
  appear(".gift-ribbon.-down", "scaleY(0)", 0.2, 0.28)
  appear(".gift-ribbon.-across", "scaleX(0)", 0.26, 0.34)
  appear(".gift-bow", "scale(0) rotate(-40deg)", 0.33, 0.46)

  const away = `translate(${goal.x - pile.x}px, ${goal.y - pile.y}px)`
  const sent = parcel.animate([
    { transform: "none", offset: 0 },
    { transform: "none", offset: TIED, easing: "ease-in" },
    { transform: `${away} rotate(-20deg) scale(0.22)`, opacity: 1, offset: 0.95 },
    { transform: `${away} scale(0.15)`, opacity: 0 }
  ], timing)
  return [...gathered, sent].map((animation) => animation.finished)
}
