import assert from "node:assert/strict"
import test from "node:test"
import worker from "./worker.js"

function ask({ path = "/games/1", method = "GET", cf, ...headers } = {}) {
  const request = new Request(`https://joffre.ca${path}`, { method, headers: { Accept: "text/html", ...headers } })
  if (cf) Object.defineProperty(request, "cf", { value: cf })
  return worker.fetch(request)
}

async function language(options) {
  return (await ask(options).text()).match(/<html lang="(\w+)">/)[1]
}

test("everything is answered 503 with the maintenance header", () => {
  for (const response of [ ask(), ask({ Accept: "*/*", path: "/cable" }), ask({ method: "POST", path: "/games/1/plays" }) ]) {
    assert.equal(response.status, 503)
    assert.equal(response.headers.get("X-Joffre-Maintenance"), "on")
    assert.equal(response.headers.get("Cache-Control"), "no-store")
  }
})

test("certificate checks still reach the server", async (context) => {
  context.mock.method(globalThis, "fetch", async (request) => new Response(request.url))
  assert.equal(await (await ask({ path: "/.well-known/acme-challenge/a" })).text(), "https://joffre.ca/.well-known/acme-challenge/a")
})

test("only pages get the page", async () => {
  assert.equal(await ask({ Accept: "application/json" }).text(), "Maintenance\n")
})

test("the page follows the picked language, then the place, then the browser", async () => {
  assert.equal(await language({ "Accept-Language": "en-CA,en;q=0.9,fr;q=0.8" }), "en")
  assert.equal(await language({ "Accept-Language": "fr-CA,fr;q=0.9,en;q=0.8" }), "fr")
  assert.equal(await language({ "Accept-Language": "de" }), "en")
  assert.equal(await language({ "Accept-Language": "en", cf: { country: "CA", regionCode: "QC" } }), "fr")
  assert.equal(await language({ Cookie: "a=1; locale=en", cf: { country: "CA", regionCode: "QC" } }), "en")
})

test("a sent form comes back to the front page instead of being sent again", async () => {
  assert.match(await ask({ method: "POST" }).text(), /\}\)\("\/"\)<\/script>/)
  assert.match(await ask().text(), /\}\)\(null\)<\/script>/)
})
