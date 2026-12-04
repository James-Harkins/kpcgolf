import { Controller } from "@hotwired/stimulus"

// Flipping the first-night-free incentive is not retroactive: it only changes what new
// signups pay. When whole-trip bookings already exist, confirm before saving a changed
// toggle so the organizer knows those costs won't recompute on their own.
export default class extends Controller {
  static targets = ["toggle"]
  static values = { warn: Boolean }

  connect() {
    this.initial = this.toggleTarget.checked
  }

  confirmChange(event) {
    if (!this.warnValue) return
    if (this.toggleTarget.checked === this.initial) return

    const message =
      "Existing Whole Enchilada bookings will not be recalculated. Only new signups " +
      "will use this setting; adjust existing bookings by hand if you want to change them. Continue?"
    if (!window.confirm(message)) event.preventDefault()
  }
}
