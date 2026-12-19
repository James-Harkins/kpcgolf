import { Controller } from "@hotwired/stimulus"

// Auto-dismisses a flash message after a delay, fading it out. Click it to dismiss early.
export default class extends Controller {
  static values = { delay: { type: Number, default: 5000 } }

  connect() {
    this.timeout = setTimeout(() => this.dismiss(), this.delayValue)
  }

  disconnect() {
    clearTimeout(this.timeout)
  }

  dismiss() {
    clearTimeout(this.timeout)
    this.element.classList.add("opacity-0")
    this.element.addEventListener("transitionend", () => this.element.remove(), { once: true })
    // Fallback in case the transition never fires (e.g. reduced-motion).
    setTimeout(() => this.element.remove(), 500)
  }
}
