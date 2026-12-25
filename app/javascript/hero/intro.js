const LONGEST = 12000
const UNTOUCHED = 3000
const FORM_USED = ["input", "pointerdown"]

export function finishIntro(hero) {
  hero.classList.add("-rested")
  hero.dispatchEvent(new CustomEvent("hero:rested", { bubbles: true }))
}

export function formUsed(form, signal) {
  return new Promise((resolve) => {
    FORM_USED.forEach((name) => form.addEventListener(name, resolve, { signal, once: true, capture: true, passive: true }))
  })
}

export function cardsLeftAlone(signal) {
  const hero = document.querySelector(".hero")
  if (!hero) return Promise.resolve()

  return new Promise((resolve) => {
    const rested = hero.classList.contains("-rested")
    let timer = setTimeout(resolve, rested ? UNTOUCHED : LONGEST)
    let played = false

    hero.addEventListener("pointerdown", () => {
      played = true
      clearTimeout(timer)
    }, { signal, capture: true, passive: true })
    hero.addEventListener("hero:rested", () => {
      if (played) return

      clearTimeout(timer)
      timer = setTimeout(resolve, UNTOUCHED)
    }, { signal, once: true })
  })
}
