import { blue, brown, red } from "./cards.js"

const WORDS = {
  en: {
    title: "Joffre is taking a short break",
    body: "We’re doing some maintenance. Your games are safe, and nobody’s turn runs out in the meantime.",
    wait: "Joffre will come back here by itself."
  },
  fr: {
    title: "Joffre prend une petite pause",
    body: "On fait un peu d’entretien. Vos parties sont en sécurité, et personne ne perd son tour pendant ce temps-là.",
    wait: "Joffre va revenir ici tout seul."
  }
}

const card = (svg) => `<img src="data:image/svg+xml,${encodeURIComponent(svg)}" alt="">`

function watch(backTo) {
  const comeBack = async () => {
    clearTimeout(window.joffreMaintenance)
    window.joffreMaintenance = setTimeout(comeBack, 15000 + Math.random() * 10000)
    if (document.hidden) return

    try {
      const response = await fetch("/up", { cache: "no-store", signal: AbortSignal.timeout(10000) })
      if (!response.ok || response.headers.has("X-Joffre-Maintenance")) return
    } catch {
      return
    }
    if (backTo) location.replace(backTo)
    else location.reload()
  }

  clearTimeout(window.joffreMaintenance)
  window.joffreMaintenance = setTimeout(comeBack, 15000)
  document.addEventListener("visibilitychange", () => document.hidden || comeBack())
  window.addEventListener("online", comeBack)
}

export function page(language, backTo) {
  const other = language === "fr" ? "en" : "fr"
  const { title, body, wait } = WORDS[language]

  return `<!DOCTYPE html>
<html lang="${language}">
  <head>
    <title>Joffre</title>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
    <meta name="color-scheme" content="light">
    <meta name="theme-color" content="#f4cd62">
    <meta name="robots" content="noindex">
    <link href="https://fonts.googleapis.com/css2?family=Jost:wght@400;500;700&family=Yellowtail&display=swap" rel="stylesheet">
    <style>
      * { box-sizing: border-box; margin: 0; }
      html { background: #1d6b70; -webkit-text-size-adjust: 100%; }
      body {
        --card: clamp(84px, 25vw, 150px);
        min-width: 320px;
        min-height: 100dvh;
        color: #fff6df;
        font: 400 1.25rem/1.45 Jost, Futura, "Century Gothic", system-ui, sans-serif;
        text-align: center;
      }
      header {
        position: relative;
        padding: calc(28px + env(safe-area-inset-top)) 16px 0;
        color: #b4232f;
        background: linear-gradient(#f4cd62 calc(100% - var(--card) * .62), transparent 0);
      }
      h1 { font: 400 clamp(5rem, 26vw, 9rem)/1 Yellowtail, "Brush Script MT", cursive; transform: rotate(-4deg); }
      .edge { position: absolute; inset: auto 0 calc(var(--card) * .62); height: 14px; background: linear-gradient(#8d9a9b 0, #f7f9f9 18%, #b9c3c4 34%, #f2f5f5 46%, #a3afb0 58%, #eef2f2 72%, #7d8b8c 100%); }
      .cards { display: flex; justify-content: center; position: relative; padding-top: 14px; }
      .cards img { width: var(--card); height: calc(var(--card) * 1.5); margin: 0 calc(var(--card) * -.09); border-radius: 6.5% / 4.34%; box-shadow: -3px 5px 14px rgba(4, 41, 44, .38); }
      .cards img:first-child { transform: translateY(6%) rotate(-9deg); }
      .cards img:last-child { transform: translateY(6%) rotate(9deg); }
      main { max-width: 34rem; margin: 0 auto; padding: 40px 24px calc(32px + env(safe-area-inset-bottom)); }
      h2 { font-size: 1.75rem; font-weight: 700; line-height: 1.2; text-wrap: balance; }
      p { margin-top: 14px; text-wrap: pretty; }
      .wait { font-weight: 500; color: #f4cd62; }
      .other { margin-top: 32px; padding-top: 20px; border-top: 1px solid rgba(255, 246, 223, .32); font-size: 1.0625rem; }
    </style>
  </head>
  <body>
    <header>
      <h1>Joffre</h1>
      <div class="edge"></div>
      <div class="cards">${card(brown)}${card(red)}${card(blue)}</div>
    </header>
    <main>
      <h2>${title}</h2>
      <p>${body}</p>
      <p class="wait" role="status">${wait}</p>
      <p class="other" lang="${other}">${WORDS[other].title}. ${WORDS[other].wait}</p>
    </main>
    <script>(${watch})(${JSON.stringify(backTo)})</script>
  </body>
</html>
`
}
