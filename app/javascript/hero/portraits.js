const INK = "#1a1c22"
const CREAM = "#fff8e7"
const ROUNDED = '<defs><clipPath id="card"><rect width="200" height="300" rx="13"/></clipPath></defs>'
const PORTRAIT_START = '<g clip-path="url(#in)">'
const BAND_START = '<rect x="0" y="254"'
const BADGE_START = '<circle cx="33" cy="132"'

export const PORTRAITS = {
  blue: {
    colors: ["#2357a5", "#f2b632", CREAM],
    hat: [55, 70, 55, 118, 70, 119.5, 77.5, 123.8, 82, 127.4, 100, 127.4, 111, 127, 118, 125, 125, 123.6, 131, 119, 148, 118, 148, 70],
    pivot: [101, 125],
    pulledDown: [-13, 35, -5],
    hair: {
      outline: "M74 132C76 119 86 121 91 114C97 119 104 112 110 119C119 116 127 121 130 133Z",
      strands: "M86 129Q88 123 92 120M101 128Q102 122 105 119M114 129Q116 124 119 122",
      fill: INK,
      light: "#8fb3e0"
    },
    lids: [[71, 157, 7, 5.4, -4], [99, 157, 8.5, 5.6, 2]]
  },
  green: {
    colors: ["#ffffff"],
    hat: [60, 85, 60, 160, 78, 167.8, 84.6, 168.6, 87, 172, 91.3, 172.4, 94.5, 167, 100.5, 165, 104, 161, 108, 157.6, 113, 154.6, 120, 151.6, 130, 149.7, 145, 149.6, 150, 152.4, 152.3, 158, 154.5, 164.6, 160, 164, 172, 160, 172, 85],
    pivot: [122, 160],
    pulledDown: [0, 19, 2],
    hair: {
      outline: "M90 176C84 140 96 121 121 119C146 119 157 136 154 166L145 160C136 150 118 152 108 160L102 176Z",
      strands: "M97 156Q99 138 111 131M107 149Q111 137 122 131M143 146Q142 137 135 131",
      fill: INK,
      light: "#8cc49a"
    },
    lids: [[123.5, 163.4, 9, 4.6, -3], [145.5, 163, 7, 4.6, 6]]
  },
  brown: {
    colors: ["#7a4526", "#cf9f74", INK],
    hat: [60, 60, 60, 200, 86, 200, 93.2, 199.4, 93.2, 194, 90, 189, 85.5, 182.5, 82.6, 176, 82, 170, 84, 164.5, 88, 159.6, 94, 155.6, 101.5, 152.6, 107, 154.2, 113, 155, 121, 155.6, 131, 155.8, 140, 154.4, 157, 154.4, 160, 158.6, 166, 158.3, 176, 162, 186, 150, 180, 60],
    pivot: [95, 190],
    pulledDown: [1, 14, 4],
    hair: {
      outline: "M94 199C82 186 78 170 81 152C84 124 102 112 126 112C150 113 164 130 163 160L150 156C130 158 112 156 104 158L96 178Z",
      strands: "M90 152Q95 130 114 123M102 148Q108 134 126 126M150 146Q148 132 138 125",
      fill: INK,
      light: "#cf9f74"
    },
    lids: [[131, 161.6, 9, 4.8, 3], [155, 162, 6, 4.4, 0]]
  },
  red: {
    colors: ["#c8242f", "#f2b632", CREAM],
    hat: [50, 65, 50, 134, 62, 136, 69, 140.4, 73.4, 138.6, 78, 137, 85, 134.2, 92, 134.6, 101, 134.4, 110, 133.4, 120, 135.2, 127, 136.5, 140, 136.4, 147, 139.8, 153.4, 145, 153.4, 147, 156.5, 147, 158, 144, 164, 146, 172, 140, 172, 65],
    pivot: [152, 142],
    pulledDown: [1, 17, -3],
    hair: {
      outline: "M73 142C72 114 90 101 114 101C140 102 156 120 157 150L148 146C140 136 118 134 104 136L84 138Z",
      strands: "M137 131Q140 121 135 112M145 136Q149 127 145 119M80 131Q81 122 86 117",
      fill: CREAM,
      light: "#ee8a7c"
    },
    lids: [[86, 148.4, 7, 4.6, 4], [112, 148.6, 9.5, 4.8, 3]]
  }
}

const ready = {}

export function layersFor(suit, src) {
  return ready[src] ||= cut(suit, src).catch((error) => {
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

async function cut(suit, src) {
  const response = await fetch(src)
  if (!response.ok) throw new Error(`Card request failed with ${response.status}`)

  const { backdrop, portrait, front, badge } = split(await response.text())
  const { hat, hair, lids } = PORTRAITS[suit]
  const outline = `M${pairs(hat).join("L")}Z`
  const layers = {
    backdrop: `${ROUNDED}<g clip-path="url(#card)">${backdrop}</g>`,
    hair: hairPiece(hair),
    body: clipped(`<path clip-rule="evenodd" d="M9 -40H191V256H9Z${outline}"/>`, portrait),
    lids: lids.map((lid) => eyelid(lid, hair.light)).join(""),
    hat: clipped(`<path d="${outline}"/>`, portrait),
    front: `${ROUNDED}<g clip-path="url(#card)">${front}</g>`,
    badge
  }

  return Object.fromEntries(Object.entries(layers).map(([name, drawing]) => [name, picture(drawing)]))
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

function hairPiece({ outline, strands, fill, light }) {
  return `<path d="${outline}" fill="${CREAM}" stroke="${CREAM}" stroke-width="11" stroke-linejoin="round"/>` +
    `<path d="${outline}" fill="${fill}" stroke="${INK}" stroke-width="4" stroke-linejoin="round"/>` +
    `<path d="${strands}" fill="none" stroke="${light}" stroke-width="2.4" stroke-linecap="round"/>`
}

function eyelid([x, y, rx, ry, turn], fill) {
  return `<g transform="translate(${x} ${y}) rotate(${turn})"><ellipse rx="${rx}" ry="${ry}" fill="${fill}"/>` +
    `<path d="M${-rx} 0Q0 ${ry * 1.3} ${rx} 0" fill="none" stroke="${INK}" stroke-width="2.2" stroke-linecap="round"/></g>`
}

function pairs(numbers) {
  return Array.from({ length: numbers.length / 2 }, (_, i) => `${numbers[i * 2]} ${numbers[i * 2 + 1]}`)
}
