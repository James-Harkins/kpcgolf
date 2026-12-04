import { Controller } from "@hotwired/stimulus"

// Nights and rounds are independent, so a golfer can play a round on a night the house is
// full, they just have to arrange their own lodging. Warn when a checked round falls on a
// full night's date.
export default class extends Controller {
  static targets = ["round", "box", "dates"]

  connect() {
    this.refresh()
  }

  refresh() {
    const dates = [...new Set(
      this.roundTargets
        .filter((r) => r.checked && r.dataset.fullNightDate)
        .map((r) => r.dataset.fullNightDate)
    )]

    if (dates.length > 0) {
      this.datesTarget.textContent = dates.join(", ")
      this.boxTarget.classList.remove("hidden")
    } else {
      this.boxTarget.classList.add("hidden")
    }
  }
}
