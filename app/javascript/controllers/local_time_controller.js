import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { format: { type: String, default: "short" } }

  connect() {
    const dt = new Date(this.element.getAttribute("datetime"))
    if (isNaN(dt)) return

    if (this.formatValue === "short") {
      this.element.textContent = dt.toLocaleString(undefined, {
        month: "short", day: "numeric", hour: "2-digit", minute: "2-digit"
      })
    } else {
      this.element.textContent = dt.toLocaleString()
    }
  }
}
