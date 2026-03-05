import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["empty"]

  connect() {
    const grid = document.getElementById("lobby_matches")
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

    const grid = document.getElementById("lobby_matches")
    const cards = grid?.querySelectorAll("[id^='match_']") || []
    this.emptyTarget.classList.toggle("hidden", cards.length > 0)
  }
}
