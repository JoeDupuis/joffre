// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import { Turbo } from "@hotwired/turbo-rails"
import "loading_bar"
import "refresh_queue"
import "screen_transitions"
import "sounds"
import "call_alert"
import "controllers"

if ("serviceWorker" in navigator) {
  navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
  navigator.serviceWorker.addEventListener("message", ({ data, ports }) => {
    if (!data?.visit) return

    ports[0].postMessage("visiting")
    Turbo.visit(data.visit)
  })
}
