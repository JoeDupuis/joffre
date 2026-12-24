import { headDrawing } from "hero/heads"

const INK = "#1a1c22"
const CREAM = "#fff8e7"
const ROUNDED = '<defs><clipPath id="card"><rect width="200" height="300" rx="13"/></clipPath></defs>'
const PORTRAIT_START = '<g clip-path="url(#in)">'
const HAT_START = '<g id="hat">'
const BAND_START = '<rect x="0" y="254"'
const BADGE_START = '<circle cx="33" cy="132"'

export const PORTRAITS = {
  "blue-0": {
    colors: ["#2357a5", "#f2b632", CREAM],
    hat: [55, 70, 55, 118, 70, 119.5, 77.5, 123.8, 82, 127.4, 100, 127.4, 111, 127, 118, 125, 125, 123.6, 131, 119, 148, 118, 148, 70],
    pivot: [101, 125],
    pulledDown: [-13, 35, -5],
    light: "#8fb3e0",
    hairInFront: true,
    lids: [[71, 157, 7, 5.4, -4], [99, 157, 8.5, 5.6, 2]]
  },
  "green-0": {
    colors: ["#ffffff"],
    hat: [60, 85, 60, 160, 78, 167.8, 84.6, 168.6, 87, 172, 91.3, 172.4, 94.5, 167, 100.5, 165, 104, 161, 108, 157.6, 113, 154.6, 120, 151.6, 130, 149.7, 145, 149.6, 150, 152.4, 152.3, 158, 154.5, 164.6, 158, 167.5, 172, 166, 172, 85],
    pivot: [122, 160],
    pulledDown: [0, 19, 2],
    light: "#8cc49a",
    lids: [[123.5, 163.4, 9, 4.6, -3], [145.5, 163, 7, 4.6, 6]]
  },
  "brown-0": {
    colors: ["#7a4526", "#cf9f74", INK],
    hat: [60, 60, 60, 200, 86, 200, 93.2, 199.4, 93.2, 194, 90, 189, 85.5, 182.5, 82.6, 176, 82, 170, 84, 164.5, 88, 159.6, 94, 155.6, 101.5, 152.6, 107, 154.2, 113, 155, 121, 155.6, 131, 155.8, 140, 154.4, 157, 154.4, 160, 158.6, 164.8, 158.4, 168, 161.8, 176, 164, 186, 150, 180, 60],
    pivot: [95, 190],
    pulledDown: [1, 14, 4],
    light: "#cf9f74",
    lids: [[131, 161.6, 9, 4.8, 3], [155, 162, 6, 4.4, 0]]
  },
  "red-0": {
    colors: ["#c8242f", "#f2b632", CREAM],
    hat: [50, 65, 50, 142, 62, 141, 69, 140.4, 73.4, 138.6, 78, 137, 85, 134.2, 92, 134.6, 101, 134.4, 110, 133.4, 120, 135.2, 127, 136.5, 140, 136.4, 147, 139.8, 153.4, 145, 153.4, 147, 156.5, 147, 158, 144, 164, 146, 172, 140, 172, 65],
    pivot: [152, 142],
    pulledDown: [1, 17, -3],
    light: "#ee8a7c",
    lids: [[86, 148.4, 7, 4.6, 4], [112, 148.6, 9.5, 4.8, 3]]
  },
  "brown-0-glasses": {
    colors: ["#7a4526", "#cf9f74", INK],
    hat: [60, 60, 60, 200, 86, 200, 93.2, 199.4, 93.2, 194, 90, 189, 85.5, 182.5, 82.2, 176, 81.6, 170, 82.8, 165.6, 86.5, 163.4, 88.6, 161.4, 89.6, 159.2, 92.3, 157, 98.5, 154, 103.8, 152, 107.7, 153, 113.8, 154.8, 122.3, 155.6, 128, 155.2, 134.2, 154.6, 140.8, 153.7, 148.5, 153.5, 156.2, 153.8, 161, 154.6, 161.3, 157.6, 165.6, 158.2, 170, 158.6, 177, 160, 186, 150, 180, 60],
    pivot: [95, 190],
    pulledDown: [1, 14, 4],
    light: "#cf9f74",
    hairInFront: true,
    lids: [[127.3, 165.2, 7.8, 4.2, -4], [155.8, 165.4, 4.8, 3.8, 3]]
  },
  "red-0-glasses": {
    colors: ["#c8242f", "#f2b632", CREAM],
    hat: [50, 65, 50, 142, 66, 140.8, 74.8, 139.7, 77.7, 138.8, 79, 134, 82, 132.9, 88, 131.7, 97, 131.1, 106, 131.3, 116, 132.6, 124, 134.2, 131.5, 135.6, 135, 136.6, 139.8, 136.3, 144.4, 138.9, 149.4, 141.4, 152.8, 143.8, 152.6, 145.4, 156.6, 145.6, 162, 146, 172, 138, 172, 65],
    pivot: [152, 142],
    pulledDown: [1, 17, -3],
    light: "#ee8a7c",
    hairInFront: true,
    lids: [[111.6, 149, 7.6, 3.8, 8], [84.6, 148.6, 4.8, 3.3, -6]]
  }
}

PORTRAITS["red-0-christmas"] = { ...PORTRAITS["red-0"], head: "red-0" }
PORTRAITS["red-0-glasses-christmas"] = { ...PORTRAITS["red-0-glasses"], head: "red-0-glasses" }

const ready = {}

export function layersFor(name, src) {
  return ready[src] ||= cut(name, src).catch((error) => {
    delete ready[src]
    throw error
  })
}

export function origin([x, y]) {
  return `${(x + 30) / 2.6}% ${(y + 70) / 3.7}%`
}

export function place(x, y, turn = 0, scale = 1) {
  return `translate(${x / 2.6}%, ${y / 3.7}%) rotate(${turn}deg) scale(${scale})`
}

async function cut(name, src) {
  const response = await fetch(src)
  if (!response.ok) throw new Error(`Card request failed with ${response.status}`)

  const { backdrop, portrait, front, badge } = split(await response.text())
  const { head = name, light, lids } = PORTRAITS[name]
  const layers = {
    backdrop: `${ROUNDED}<g clip-path="url(#card)">${backdrop}</g>`,
    hair: headDrawing(head),
    ...undress(portrait, PORTRAITS[name].hat),
    lids: lids.map((lid) => eyelid(lid, light)).join(""),
    front: `${ROUNDED}<g clip-path="url(#card)">${front}</g>`,
    badge
  }

  return Object.fromEntries(Object.entries(layers).map(([name, drawing]) => [name, picture(drawing)]))
}

function undress(portrait, hat) {
  const hatAt = portrait.indexOf(HAT_START)
  if (hatAt > 0) return { body: portrait.slice(0, hatAt), hat: portrait.slice(hatAt) }

  const outline = `M${pairs(hat).join("L")}Z`
  return {
    body: clipped(`<path clip-rule="evenodd" d="M9 -40H191V256H9Z${outline}"/>`, portrait),
    hat: clipped(`<path d="${outline}"/>`, portrait)
  }
}

function split(svg) {
  const start = svg.indexOf(">", svg.indexOf('<g clip-path="url(#k)"')) + 1
  const portraitAt = svg.indexOf(PORTRAIT_START)
  const bandAt = svg.indexOf(BAND_START)
  const end = svg.lastIndexOf("</g>")
  if (!start || portraitAt < start || bandAt < portraitAt || end < bandAt) throw new Error("Unexpected card drawing")

  const badgeAt = svg.indexOf(BADGE_START)
  const frontEnd = badgeAt < 0 ? end : badgeAt
  const portrait = svg.slice(portraitAt + PORTRAIT_START.length, bandAt)

  return {
    backdrop: svg.slice(start, portraitAt),
    portrait: portrait.slice(0, portrait.lastIndexOf("</g>")),
    front: svg.slice(bandAt, frontEnd) + svg.slice(end + 4).replace("</svg>", ""),
    badge: badgeAt < 0 ? "" : svg.slice(badgeAt, end)
  }
}

function picture(drawing) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-30 -70 260 370" width="780" height="1110">${drawing}</svg>`
  return URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" }))
}

function clipped(shape, drawing) {
  return `<defs><clipPath id="cut">${shape}</clipPath></defs><g clip-path="url(#cut)">${drawing}</g>`
}

function eyelid([x, y, rx, ry, turn], fill) {
  return `<g transform="translate(${x} ${y}) rotate(${turn})"><ellipse rx="${rx}" ry="${ry}" fill="${fill}"/>` +
    `<path d="M${-rx} 0Q0 ${ry * 1.3} ${rx} 0" fill="none" stroke="${INK}" stroke-width="2.2" stroke-linecap="round"/></g>`
}

function pairs(numbers) {
  return Array.from({ length: numbers.length / 2 }, (_, i) => `${numbers[i * 2]} ${numbers[i * 2 + 1]}`)
}
