import { RIBBONS } from "gifts/drawing"
import { wait } from "hero/motion"
import { play } from "sounds"

const PAPERS = {
  blue: ["#2357a5", "#f2b632", "#c98d12"],
  green: ["#23774a", "#c8242f", "#8d1620"],
  brown: ["#7a4526", "#fff1d2", "#d9b98a"],
  red: ["#c8242f", "#f2b632", "#c98d12"]
}
const FIRST_OPENS = 2300
const NEXT_OPENS = 850

export function wrap(card, dealt) {
  const [paper, ribbon, fold] = PAPERS[card.suit]
  const gift = document.createElement("div")
  gift.className = "gift-wrap"
  gift.innerHTML = `<i class="half -left"><i class="paper"></i></i><i class="half -right"><i class="paper"></i></i>${RIBBONS}`
  gift.style.setProperty("--gift-paper", paper)
  gift.style.setProperty("--gift-ribbon", ribbon)
  gift.style.setProperty("--gift-fold", fold)
  card.mover.append(gift)

  return new Promise((unwrapped) => {
    let opened = false
    const open = () => {
      if (opened || !gift.isConnected) return

      opened = true
      unwrap(card, gift, [paper, ribbon, "#fff6df"]).then(unwrapped)
    }
    gift.addEventListener("pointerdown", (event) => {
      event.stopPropagation()
      open()
    })
    dealt.then(() => setTimeout(open, FIRST_OPENS + card.index * NEXT_OPENS))
  })
}

async function unwrap(card, gift, colors) {
  const move = (selector, frames, options) => gift.querySelector(selector).animate(frames, { fill: "forwards", ...options }).finished.catch(() => {})
  const loosen = (turn) => [{ transform: "none" }, { transform: `scale(0.1, 0.3) rotate(${turn}deg)` }]
  const tear = (side) => [
    { transform: "none", opacity: 1 },
    { transform: `translate(${side * 20}%, -4%) rotate(${side * 9}deg)`, opacity: 1, offset: 0.3 },
    { transform: `translate(${side * 85}%, 60%) rotate(${side * 48}deg) scale(0.8)`, opacity: 0 }
  ]

  card.slot.style.zIndex = 3
  play("lift")
  await move(".gift-bow", [0, -9, 9, -6, 0].map((turn) => ({ rotate: `${turn}deg` })), { duration: 340 })
  move(".loop.-left", loosen(20), { duration: 230 })
  move(".loop.-right", loosen(-20), { duration: 230 })
  move(".gift-bow", [
    { transform: "none", opacity: 1 },
    { transform: "translateY(-70%) rotate(-50deg) scale(1.1)", opacity: 1, offset: 0.55 },
    { transform: "translateY(30%) rotate(-140deg) scale(0.8)", opacity: 0 }
  ], { duration: 760, delay: 130, easing: "cubic-bezier(.2, .7, .5, 1)" })
  move(".gift-ribbon.-down", [{ transform: "none" }, { transform: "translateY(12%) scaleY(0)" }], { duration: 300, delay: 170, easing: "ease-in" })
  move(".gift-ribbon.-across", [{ transform: "none" }, { transform: "translateX(-10%) scaleX(0)" }], { duration: 300, delay: 170, easing: "ease-in" })
  await wait(420)
  if (!gift.isConnected) return

  const { x, y } = card.middle()
  play("card")
  card.stage.shower.burst(x, y, { shape: "brown", colors, count: 26, power: 360 })
  const torn = { duration: 720, easing: "cubic-bezier(.3, .2, .6, 1)" }
  await Promise.all([move(".half.-left", tear(-1), torn), move(".half.-right", tear(1), torn)])
  gift.remove()
  card.lower()
}
