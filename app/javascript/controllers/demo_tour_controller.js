import { Controller } from "@hotwired/stimulus"

// The public demo's guided tour: a dismissible, multi-step overlay that points the visitor at
// each KPC feature on the live sample club. Slides are rendered server-side; this steps through
// them and auto-opens on arrival (?demo_tour=1). Purely client-side, it writes nothing.
export default class extends Controller {
  static targets = ["modal", "slide", "dot", "counter", "back", "next"]
  static values = { auto: Boolean }

  connect() {
    this.index = 0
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

  backdrop(event) {
    if (event.target === this.modalTarget) this.close()
  }

  close() {
    this.modalTarget.classList.add("hidden")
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
