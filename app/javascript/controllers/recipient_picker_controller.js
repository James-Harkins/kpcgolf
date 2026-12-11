import { Controller } from "@hotwired/stimulus"

// Drives a broadcast compose form's recipient picker, shared by the platform operator
// broadcast and the per-club owner broadcast: shows only the block the chosen audience needs
// (any of a club picker, a confirm-everyone box, or the individual golfer list that a given
// form uses), keeps a running "N of M selected" count with a select-all toggle, and CLEARS
// the checked golfers whenever the audience leaves "individual" so they're never carried into
// a later send. The server enforces the same rule (it reads individual ids only for the
// individual audience), so this is the client half of a defended pair. Blocks a form doesn't
// render are simply absent targets and skipped.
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
