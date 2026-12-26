const PROVIDERS = {
  gmail: ["com"],
  hotmail: ["com", "ca", "fr"],
  outlook: ["com", "fr"],
  yahoo: ["com", "ca", "fr"],
  icloud: ["com"],
  videotron: ["ca"],
  sympatico: ["ca"],
  cogeco: ["ca"]
}
const WORLDWIDE = ["hotmail", "outlook", "yahoo"]
const REAL_LOOKALIKES = ["mail", "email", "ymail", "fmail", "zmail", "foxmail", "hanmail", "cloud"]
const CUT_SHORT = ["co", "cm", "om"]

export function suggestedAddress(address) {
  const [, person, name, ending] = address.trim().toLowerCase().match(/^(.+)@([^@.]+)\.([^@]+)$/) || []
  if (!name || REAL_LOOKALIKES.includes(name)) return null

  const provider = nearestProvider(name)
  if (!provider) return null

  const domain = `${provider}.${endingFor(provider, ending)}`
  return domain === `${name}.${ending}` ? null : `${person}@${domain}`
}

function nearestProvider(name) {
  if (name in PROVIDERS) return name

  return Object.keys(PROVIDERS).find((provider) => distance(name, provider) <= mistakesAllowed(name, provider))
}

function mistakesAllowed(name, provider) {
  return provider.length > 6 && name[0] === provider[0] ? 2 : 1
}

function endingFor(provider, ending) {
  const endings = PROVIDERS[provider]
  if (endings.includes(ending)) return ending

  const abroad = /^([a-z]{2}|(co|com)\.[a-z]{2})$/.test(ending) && !CUT_SHORT.includes(ending)
  return abroad && WORLDWIDE.includes(provider) ? ending : endings[0]
}

function distance(a, b) {
  const rows = Array.from({ length: a.length + 1 }, (_, i) => [i])
  for (let j = 1; j <= b.length; j++) rows[0][j] = j

  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      const change = a[i - 1] === b[j - 1] ? 0 : 1
      rows[i][j] = Math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + change)
      const swapped = i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]
      if (swapped) rows[i][j] = Math.min(rows[i][j], rows[i - 2][j - 2] + 1)
    }
  }

  return rows[a.length][b.length]
}
