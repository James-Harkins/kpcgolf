import { Controller } from "@hotwired/stimulus"

// Estimates a per-golfer, per-night lodging cost (total ÷ golfers ÷ nights) and, on request,
// drops it into the cost field. A hint only; the organizer always keeps the final number.
export default class extends Controller {
  static targets = ["total", "golfers", "nights", "result", "apply", "costField"]

  connect() {
    this.recalculate()
  }

  recalculate() {
    const per = this.perGolfer()
    if (per === null) {
      this.resultTarget.textContent = "Enter a total and a headcount."
      this.applyTarget.disabled = true
      this.applyTarget.textContent = "Use this"
      this.suggested = null
      return
    }
    this.suggested = per
    this.resultTarget.textContent = `≈ $${per} per golfer, per night`
    this.applyTarget.disabled = false
    this.applyTarget.textContent = `Use $${per}`
  }

  apply() {
    if (this.suggested === null || this.suggested === undefined) return
    this.costFieldTarget.value = this.suggested
    this.costFieldTarget.dispatchEvent(new Event("input", { bubbles: true }))
  }

  perGolfer() {
    const total = parseFloat(this.totalTarget.value)
    const golfers = parseInt(this.golfersTarget.value, 10)
    const nights = parseInt(this.nightsTarget.value, 10) || 1
    if (!(total > 0) || !(golfers > 0) || !(nights > 0)) return null
    return Math.round((total / golfers / nights) * 100) / 100
  }
}
