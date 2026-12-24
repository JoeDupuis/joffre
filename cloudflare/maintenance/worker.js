import { page } from "./page.js"

const HEADERS = { "X-Joffre-Maintenance": "on", "Retry-After": "60", "Cache-Control": "no-store" }

export default {
  fetch(request) {
    if (new URL(request.url).pathname.startsWith("/.well-known/")) return fetch(request)
    if (!request.headers.get("Accept")?.includes("text/html")) return new Response("Maintenance\n", { status: 503, headers: HEADERS })

    return new Response(page(languageOf(request), backTo(request)), {
      status: 503,
      headers: { ...HEADERS, "Content-Type": "text/html; charset=utf-8", "X-Frame-Options": "SAMEORIGIN", "X-Robots-Tag": "noindex" }
    })
  }
}

function backTo(request) {
  return [ "GET", "HEAD" ].includes(request.method) ? null : "/"
}

function languageOf(request) {
  const picked = request.headers.get("Cookie")?.match(/(?:^|;\s*)locale=(en|fr)(?:;|$)/)?.[1]
  if (picked) return picked
  if (request.cf?.country === "FR" || request.cf?.regionCode === "QC") return "fr"

  const spoken = (request.headers.get("Accept-Language") || "").toLowerCase().match(/\b(?:en|fr)\b/)
  return spoken?.[0] || "en"
}
