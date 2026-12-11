import { Controller } from "@hotwired/stimulus"

// Drives the operator broadcast compose form: shows only the block the chosen audience needs
// (a club picker, the confirm-everyone box, or the individual golfer list), keeps a running
// "N of M selected" count with a select-all toggle, and CLEARS the checked golfers whenever
// the audience leaves "individual" so they're never carried into a later send. The server
// enforces the same rule (it reads individual ids only for the individual audience), so this
// is the client half of a defended pair.
export default class extends Controller {
  static targets = ["audience", "clubBlock", "everyoneBlock", "individualBlock", "person", "selectAll", "count"]

  connect() {
    this.refresh()
    this.updateCount()
  }

  audienceChanged() {
    if (this.audience !== "individual") this.clearPeople()
    this.refresh()
  }

  get audience() {
    return this.hasAudienceTarget ? this.audienceTarget.value : "everyone"
  }

  refresh() {
    this.show(this.clubBlockTargets, this.audience === "club")
    this.show(this.everyoneBlockTargets, this.audience === "everyone")
    this.show(this.individualBlockTargets, this.audience === "individual")
  }

  toggleAll() {
    const checked = this.hasSelectAllTarget && this.selectAllTarget.checked
    this.personTargets.forEach((box) => { box.checked = checked })
    this.updateCount()
  }

  updateCount() {
    const total = this.personTargets.length
    const selected = this.personTargets.filter((box) => box.checked).length
    if (this.hasCountTarget) this.countTarget.textContent = `${selected} of ${total} selected`
    if (this.hasSelectAllTarget) this.selectAllTarget.checked = total > 0 && selected === total
  }

  clearPeople() {
    this.personTargets.forEach((box) => { box.checked = false })
    if (this.hasSelectAllTarget) this.selectAllTarget.checked = false
    this.updateCount()
  }

  show(elements, visible) {
    elements.forEach((el) => el.classList.toggle("hidden", !visible))
  }
}
