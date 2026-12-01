import { Controller } from "@hotwired/stimulus"

// Toggles light/dark by flipping data-theme on <html> and persisting the choice.
export default class extends Controller {
  connect() {
    this.render()
  }

  toggle() {
    const next = this.current() === "dark" ? "light" : "dark"
    document.documentElement.setAttribute("data-theme", next)
    try {
      localStorage.setItem("theme", next)
    } catch (e) {}
    this.render()
  }

  current() {
    return document.documentElement.getAttribute("data-theme")
  }

  render() {
    const dark = this.current() === "dark"
    this.element.textContent = dark ? "☀️" : "🌙"
    this.element.setAttribute("aria-label", dark ? "Switch to light mode" : "Switch to dark mode")
  }
}
