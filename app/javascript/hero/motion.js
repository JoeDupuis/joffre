export const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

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
