import { Controller } from "@hotwired/stimulus"

// Shows only the trip-form fields that the chosen cost format uses: the even_split basis and
// budget, the KPC first-night-free incentive, and the deposit date (KPC or even_split budget).
// The server renders the right blocks for the saved format too, so this just keeps the form in
// step as the owner changes their pick. When the format is locked (golfers already registered)
// there are no format radios, so it falls back to the saved format value.
export default class extends Controller {
  static targets = ["format", "basis", "evenSplitBlock", "budgetBlock", "firstNightBlock", "depositBlock"]
  static values = { currentFormat: String }

  connect() {
    this.refresh()
  }

  refresh() {
    const format = this.selected(this.formatTargets) || this.currentFormatValue
    const basis = this.selected(this.basisTargets)
    const isKpc = format === "kpc"
    const isEven = format === "even_split"
    const depositsOk = isKpc || (isEven && basis === "budget")

    this.show(this.evenSplitBlockTargets, isEven)
    this.show(this.budgetBlockTargets, isEven && basis === "budget")
    this.show(this.firstNightBlockTargets, isKpc)
    this.show(this.depositBlockTargets, depositsOk)
  }

  selected(radios) {
    const checked = radios.find((radio) => radio.checked)
    return checked ? checked.value : ""
  }

  show(elements, visible) {
    elements.forEach((el) => el.classList.toggle("hidden", !visible))
  }
}
