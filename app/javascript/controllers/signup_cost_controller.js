import { Controller } from "@hotwired/stimulus"

// Live, sticky cost counter on the signup form. Sums the checked nights and rounds, comps the
// first (earliest) night when every night is checked and the trip offers it, and shows $0 for
// admins (who ride free). Mirrors Golfer#trip_net_total_cost.
export default class extends Controller {
  static targets = ["night", "round", "total"]
  static values = { admin: Boolean, firstNightFree: Boolean, firstNightCost: Number, nightCount: Number }

  connect() {
    this.refresh()
  }

  refresh() {
    this.totalTarget.textContent = this.format(this.adminValue ? 0 : this.subtotal())
  }

  subtotal() {
    const checkedNights = this.nightTargets.filter((n) => n.checked)
    let sum = 0
    checkedNights.forEach((n) => { sum += Number(n.dataset.cost) })
    this.roundTargets.filter((r) => r.checked).forEach((r) => { sum += Number(r.dataset.cost) })
    if (this.firstNightFreeValue && this.nightCountValue > 0 && checkedNights.length === this.nightCountValue) {
      sum -= this.firstNightCostValue
    }
    return Math.max(sum, 0)
  }

  format(dollars) {
    return "$" + dollars.toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 })
  }
}
