// tournament_lobby_grid_controller.js
//
// Watches the #tournament_list grid for child mutations and toggles the
// empty state element when there are no tournament cards present.

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["empty"]

  connect() {
    const grid = document.getElementById("tournament_list")
    if (!grid) return

    this.observer = new MutationObserver(() => this.toggleEmpty())
    this.observer.observe(grid, { childList: true })
    this.toggleEmpty()
  }

  disconnect() {
    this.observer?.disconnect()
  }

  toggleEmpty() {
    if (!this.hasEmptyTarget) return

    const grid = document.getElementById("tournament_list")
    const cards = grid?.querySelectorAll("[id^='tournament_']") || []
    this.emptyTarget.classList.toggle("hidden", cards.length > 0)
  }
}
