const LONGEST_PAINT = 1200
const STEADY_FRAME = 40

export const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export const nextFrame = () => new Promise((resolve) => requestAnimationFrame(resolve))

export async function painted() {
  const start = await nextFrame()
  let before = await nextFrame()
  let steady = 0
  while (steady < 2 && before - start < LONGEST_PAINT) {
    const now = await nextFrame()
    steady = now - before < STEADY_FRAME ? steady + 1 : 0
    before = now
  }
}

export function random(low, high) {
  return low + Math.random() * (high - low)
}

export function animate(element, frames, duration, easing = "linear") {
  return element.animate(frames, { duration, easing }).finished.catch(() => {})
}

export async function loadPicture(src) {
  const image = new Image()
  image.src = src
  await image.decode()
  return image
}
