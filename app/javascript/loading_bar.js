import { Turbo } from "@hotwired/turbo-rails"

const adapter = Turbo.session.adapter
const showLater = adapter.showVisitProgressBarAfterDelay

adapter.showVisitProgressBarAfterDelay = () => {
  window.clearTimeout(adapter.visitProgressBarTimeout)
  showLater.call(adapter)
}
