const INK = "#1a1c22"
const CREAM = "#fff8e7"
const YELLOW = "#f2b632"
const RED = "#c8242f"
const BLUE = "#2357a5"
const GREEN = "#23794b"
const BROWN = "#7a4526"

export const SURPRISES = {
  blue: { seat: [101, 126], drawing: mouse },
  green: { seat: [121, 124], drawing: smallerHat },
  brown: { seat: [124, 118], drawing: duck },
  red: { seat: [114, 112], drawing: hiddenCards, behind: true }
}

function mouse() {
  const outline = "M82 128C78 116 79 104 84 97C70 98 63 88 66 78C69 67 84 64 91 73C94 77 95 81 94 86Q101 83 108 86C107 81 108 77 111 73C118 64 133 67 136 78C139 88 132 98 118 97C123 104 124 116 120 128Z"
  return cutOut(outline, "#8fb3e0") +
    `<ellipse cx="79.5" cy="82" rx="7.5" ry="8" fill="${CREAM}"/><ellipse cx="122.5" cy="82" rx="7.5" ry="8" fill="${CREAM}"/>` +
    `<path d="M88 113C88 105 95 107 101 104C107 107 114 105 114 113C114 121 108 124 101 124C94 124 88 121 88 113Z" fill="${CREAM}"/>` +
    `<circle cx="91.5" cy="99.5" r="3.8" fill="${INK}"/><circle cx="110.5" cy="99.5" r="3.8" fill="${INK}"/>` +
    `<circle cx="92.7" cy="98.2" r="1.2" fill="${CREAM}"/><circle cx="111.7" cy="98.2" r="1.2" fill="${CREAM}"/>` +
    `<ellipse cx="101" cy="108" rx="4.6" ry="3.4" fill="${RED}" stroke="${INK}" stroke-width="1.6"/>` +
    line("M101 111V115M101 115Q97 119 93.5 116M101 115Q105 119 108.5 116", INK, 2) +
    line("M84 109L70 106M84 114L71 116M118 109L132 106M118 114L131 116", INK, 1.8)
}

function smallerHat(hat) {
  return `<g transform="translate(121 126) scale(.68) translate(-118 -158)">${hat}</g>`
}

function duck() {
  const outline = "M88 88C95 90 100 91 106 89C104 84 104 81 105 77C107 62 121 55 133 59C143 62 148 71 146 80C145 85 142 88 140 91C149 97 149 111 139 117C126 123 107 122 97 114C90 108 87 98 88 88Z"
  const beak = "M144 71C150 70 157 71 161 74C158 82 150 85 143 82Z"
  return halo(outline) + halo(beak) + solid(outline, YELLOW) + solid(beak, RED) +
    line("M104 100C108 110 122 111 129 101", INK, 3) +
    line("M112 77Q113 68 120 65", CREAM, 3) +
    `<circle cx="133" cy="72" r="4.2" fill="${INK}"/><circle cx="134.4" cy="70.5" r="1.4" fill="${CREAM}"/>`
}

function hiddenCards() {
  const cards = [
    [-34, BLUE, `<path d="M0 -9L10 8H-10Z"/>`],
    [34, BROWN, `<rect x="-7.5" y="-7.5" width="15" height="15"/>`],
    [0, GREEN, `<circle r="9.5"/>`]
  ]
  return cards.map(([turn, color, shape]) =>
    `<g transform="translate(114 122) rotate(${turn}) translate(0 -47)">` +
    `<rect x="-17" y="-25" width="34" height="50" rx="4" fill="${CREAM}" stroke="${CREAM}" stroke-width="10"/>` +
    `<rect x="-17" y="-25" width="34" height="50" rx="4" fill="${CREAM}" stroke="${INK}" stroke-width="3.5"/>` +
    `<g fill="${color}" transform="translate(${Math.sign(turn) * 4} -9)">${shape}</g></g>`
  ).join("")
}

function cutOut(outline, fill) {
  return halo(outline) + solid(outline, fill)
}

function halo(outline) {
  return `<path d="${outline}" fill="${CREAM}" stroke="${CREAM}" stroke-width="10" stroke-linejoin="round"/>`
}

function solid(outline, fill) {
  return `<path d="${outline}" fill="${fill}" stroke="${INK}" stroke-width="3.5" stroke-linejoin="round"/>`
}

function line(path, color, width) {
  return `<path d="${path}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round"/>`
}
