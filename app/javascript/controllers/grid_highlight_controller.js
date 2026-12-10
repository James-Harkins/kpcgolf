import { Controller } from "@hotwired/stimulus"

// Tap a grid row to pin it, which dims the other rows for contrast; tap it again
// (or any other row) to move or clear the pin. Desktop also gets hover dimming
// via CSS, so this controller only handles the click-to-pin path for touch.
// Used on the attendance, bed-week, and scoreboard grids.
export default class extends Controller {
  static targets = ["row"]

  toggle(event) {
    const row = event.currentTarget
    const wasPinned = row.classList.contains("hl-pinned")
    this.clear()
    if (!wasPinned) {
      row.classList.add("hl-pinned")
      this.element.classList.add("hl-has-pinned")
    }
  }

  clear() {
    this.rowTargets.forEach((row) => row.classList.remove("hl-pinned"))
    this.element.classList.remove("hl-has-pinned")
  }
}
