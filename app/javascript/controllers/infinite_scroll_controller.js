import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String }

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
    const grid = document.getElementById("lobby_matches")
    if (!grid) return

    const seen = new Set()
    grid.querySelectorAll("[id^='match_']").forEach((card) => {
      if (seen.has(card.id)) {
        card.remove()
      } else {
        seen.add(card.id)
      }
    })
  }
}
