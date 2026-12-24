# Pin npm packages by running ./bin/importmap

pin "application"
pin "call"
pin "passkey_browser"
pin "refresh_queue"
pin "screen_transitions"
pin "sounds"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin_all_from "app/javascript/hero", under: "hero"
pin_all_from "app/javascript/gifts", under: "gifts"
