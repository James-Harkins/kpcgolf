import { Controller } from "@hotwired/stimulus"

// Simple client-side tabs: buttons carry data-tab, panels carry data-tab; the first shows.
export default class extends Controller {
  static targets = ["tab", "panel"]

  connect() {
    const first = this.tabTargets[0]
    if (first) this.show(first.dataset.tab)
  }

  select(event) {
    this.show(event.currentTarget.dataset.tab)
  }

  show(name) {
    this.panelTargets.forEach((panel) => {
      panel.classList.toggle("hidden", panel.dataset.tab !== name)
    })
    this.tabTargets.forEach((tab) => {
      const active = tab.dataset.tab === name
      tab.classList.toggle("border-emerald-700", active)
      tab.classList.toggle("text-emerald-700", active)
      tab.classList.toggle("border-transparent", !active)
      tab.classList.toggle("text-stone-500", !active)
    })
  }
}
