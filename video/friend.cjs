const { chromium } = require(process.env.PLAYWRIGHT || "playwright-core")
const [ , , game, name = "marc", mobile ] = process.argv
;(async () => {
  const browser = await chromium.launch({ ...(process.env.CHANNEL ? { channel: process.env.CHANNEL } : {}), args: [ "--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream" ] })
  const page = await browser.newPage({ locale: "en-CA", permissions: [ "microphone" ], ...(mobile ? { viewport: { width: 412, height: 860 } } : {}) })
  page.on("console", (message) => message.type() === "error" && console.log("page:", message.text()))
  await page.goto("http://localhost:3000/session/password")
  await page.fill("[name=email_address]", `${name}@example.com`)
  await page.fill("[name=password]", "password")
  await page.keyboard.press("Enter")
  await page.waitForURL((url) => !url.pathname.startsWith("/session"))
  await page.goto(`http://localhost:3000/games/${game}`)
  await page.waitForSelector(".call-button:not([hidden])")
  if (process.env.JOIN === "after") {
    console.log("waiting")
    await page.waitForFunction(() => import("call").then(({ state }) => window.friends = document.querySelector(".call-bar:not([hidden])")), null, { timeout: 600000 })
    await page.waitForTimeout(3000)
  }
  if (process.env.JOIN !== "no") {
    await page.click(".call-button")
    await page.waitForSelector(".table-app.-in-call")
  }
  await page.waitForTimeout(1500)
  await page.screenshot({ path: process.env.SHOT || "friend.png" })
  console.log("ready", page.url())
  setInterval(async () => console.log("sees", await page.evaluate(() => import("call").then(({ state }) => JSON.stringify(state().people))).catch(String)), 5000)
})()
