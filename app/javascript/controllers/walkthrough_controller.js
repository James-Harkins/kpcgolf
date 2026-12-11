import { Controller } from "@hotwired/stimulus"

// A dismissible, multi-step first-run walkthrough modal. The slides are rendered server-side
// (one script per role); this steps through them, auto-opening on a first visit and marking
// the walkthrough seen (once) when it closes. The "Show me around" link reopens it anytime.
export default class extends Controller {
  static targets = ["modal", "slide", "dot", "counter", "back", "next"]
  static values = { auto: Boolean, dismissUrl: String }

  connect() {
    this.index = 0
    this.dismissed = false
    if (this.autoValue) this.open()
  }

  open() {
    this.index = 0
    this.modalTarget.classList.remove("hidden")
    this.render()
  }

  next() {
    if (this.index < this.slideTargets.length - 1) {
      this.index++
      this.render()
    } else {
      this.close()
    }
  }

  back() {
    if (this.index > 0) {
      this.index--
      this.render()
    }
  }

  // Close when the backdrop itself is clicked, not a click inside the card.
  backdrop(event) {
    if (event.target === this.modalTarget) this.close()
  }

  close() {
    this.modalTarget.classList.add("hidden")
    if (this.autoValue && !this.dismissed) {
      this.dismissed = true
      this.markSeen()
    }
  }

  markSeen() {
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    fetch(this.dismissUrlValue, {
      method: "POST",
      headers: { "X-CSRF-Token": token, Accept: "application/json" },
      credentials: "same-origin"
    }).catch(() => {})
  }

  render() {
    const last = this.slideTargets.length - 1
    this.slideTargets.forEach((slide, i) => slide.classList.toggle("hidden", i !== this.index))
    this.dotTargets.forEach((dot, i) => {
      dot.classList.toggle("bg-emerald-600", i === this.index)
      dot.classList.toggle("bg-stone-300", i !== this.index)
    })
    if (this.hasCounterTarget) this.counterTarget.textContent = `${this.index + 1} of ${this.slideTargets.length}`
    if (this.hasBackTarget) this.backTarget.classList.toggle("invisible", this.index === 0)
    if (this.hasNextTarget) this.nextTarget.textContent = this.index === last ? "Done" : "Next →"
  }
}
