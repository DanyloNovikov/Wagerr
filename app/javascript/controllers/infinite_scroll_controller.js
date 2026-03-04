// infinite_scroll_controller.js
//
// Observes the element and fires a Turbo Stream request when it scrolls
// into view (with a 200px buffer). After loading, deduplicates any cards
// that may have been inserted by both initial render and the stream.
//
// Values:
//   url        (String) — Turbo Stream URL to fetch on intersection
//   gridId     (String) — ID of the grid element to deduplicate (default: "lobby_matches")
//   cardPrefix (String) — id prefix of card elements to deduplicate (default: "match_")

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = {
    url:        String,
    gridId:     { type: String, default: "lobby_matches" },
    cardPrefix: { type: String, default: "match_" }
  }

  connect() {
    this.observer = new IntersectionObserver(
      (entries) => {
        if (entries[0].isIntersecting) this.loadMore()
      },
      { rootMargin: "200px" }
    )
    this.observer.observe(this.element)
  }

  disconnect() {
    this.observer?.disconnect()
  }

  async loadMore() {
    this.observer.disconnect()

    try {
      const response = await fetch(this.urlValue, {
        headers: { "Accept": "text/vnd.turbo-stream.html" }
      })
      if (response.ok) {
        const html = await response.text()
        Turbo.renderStreamMessage(html)
        this.deduplicateCards()
      }
    } catch (error) {
      console.error("[InfiniteScroll] Failed:", error)
      this.observer.observe(this.element)
      return
    }

    this.observer.observe(this.element)
  }

  deduplicateCards() {
    const grid = document.getElementById(this.gridIdValue)
    if (!grid) return

    const seen = new Set()
    grid.querySelectorAll(`[id^='${this.cardPrefixValue}']`).forEach((card) => {
      if (seen.has(card.id)) {
        card.remove()
      } else {
        seen.add(card.id)
      }
    })
  }
}
