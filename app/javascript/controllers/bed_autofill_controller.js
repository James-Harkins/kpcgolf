import { Controller } from "@hotwired/stimulus"

// Fills the bed slot dropdowns by priority. Pass 1 gives each golfer their own bed, best
// bed (rank 1) to highest priority. Pass 2 doubles the remaining golfers into the
// lowest-ranked shared beds. Nothing is saved until the admin clicks Save, so they can
// rearrange first.
export default class extends Controller {
  autofill() {
    const selects = Array.from(this.element.querySelectorAll("select[data-bed-id]"))
    if (selects.length === 0) return

    const beds = {}
    selects.forEach((select) => {
      const id = select.dataset.bedId
      if (!beds[id]) beds[id] = { rank: parseInt(select.dataset.bedRank, 10), slots: [] }
      beds[id].slots[parseInt(select.dataset.slot, 10) - 1] = select
    })
    const bedList = Object.keys(beds).map((id) => beds[id])

    // Golfer trip ids in priority order (the dropdown options are already sorted).
    const golfers = Array.from(selects[0].options)
      .map((option) => option.value)
      .filter((value) => value !== "")

    selects.forEach((select) => { select.value = "" })

    let next = 0
    bedList.sort((a, b) => a.rank - b.rank)
    bedList.forEach((bed) => {
      if (next < golfers.length) bed.slots[0].value = golfers[next++]
    })

    bedList.sort((a, b) => b.rank - a.rank)
    bedList.forEach((bed) => {
      if (next < golfers.length && bed.slots.length > 1) bed.slots[1].value = golfers[next++]
    })
  }
}
