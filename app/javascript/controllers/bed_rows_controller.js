import { Controller } from "@hotwired/stimulus"

// Adds and removes bed rows on the house form. New rows are named new_beds[i][...];
// existing rows (rendered server-side) remove by ticking their hidden _destroy box and
// hiding the row, so the save path can delete them.
export default class extends Controller {
  static targets = ["rows", "template"]

  connect() {
    this.index = 0
  }

  addRow() {
    const markup = this.templateTarget.innerHTML.replace(/NEW_ROW/g, this.index++)
    this.rowsTarget.insertAdjacentHTML("beforeend", markup)
  }

  // Remove a not-yet-saved row outright.
  removeNew(event) {
    event.target.closest("tr").remove()
  }

  // Mark an existing bed for deletion and collapse its row.
  removeExisting(event) {
    const row = event.target.closest("tr")
    const destroy = row.querySelector("input[data-destroy]")
    if (destroy) destroy.value = "1"
    row.classList.add("hidden")
  }
}
