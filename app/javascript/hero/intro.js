const LONGEST = 12000
const TOUCHES = ["input", "pointerdown"]

export function finishIntro(hero) {
  hero.classList.add("-rested")
  hero.dispatchEvent(new CustomEvent("hero:rested", { bubbles: true }))
}

export function introOver(form, signal) {
  if (!document.querySelector(".hero:not(.-rested)")) return Promise.resolve()

  return new Promise((resolve) => {
    const timer = setTimeout(resolve, LONGEST)
    const over = () => {
      clearTimeout(timer)
      resolve()
    }
    document.addEventListener("hero:rested", over, { signal, once: true })
    TOUCHES.forEach((name) => form.addEventListener(name, over, { signal, once: true, capture: true, passive: true }))
  })
}
