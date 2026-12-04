import { Controller } from "@hotwired/stimulus"

// Hides the per-golfer cost field when a round is marked a-la-carte, since golfers pay the
// course directly and that round never lands on the trip bill.
export default class extends Controller {
  static targets = ["cost", "aLaCarte"]

  connect() {
    this.toggle()
  }

  toggle() {
    this.costTarget.classList.toggle("hidden", this.aLaCarteTarget.checked)
  }
}
