// app/javascript/controllers/match_privacy_controller.js
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { addresses: { type: Array, default: [] }, creator: { type: String, default: "" } }
  static targets = ["creatorOnly"]

  connect() {
    this.applyPrivacy()
    this._observer = new MutationObserver(() => this.applyPrivacy())
    this._observer.observe(this.element, { childList: true, subtree: true })
  }

  disconnect() {
    this._observer?.disconnect()
  }

  applyPrivacy() {
    const myAddr = (localStorage.getItem("starkzeal_address") || "").toLowerCase()
    const participants = this.addressesValue.map(a => a.toLowerCase())
    const creatorAddr = this.creatorValue.toLowerCase()

    // Show creator-only elements only for the match creator
    this.creatorOnlyTargets.forEach(el => {
      el.classList.toggle("hidden", !myAddr || myAddr !== creatorAddr)
    })

    if (myAddr && participants.includes(myAddr)) return

    // Disconnect observer before mutating DOM to prevent infinite loop
    this._observer?.disconnect()

    this.element.querySelectorAll(".match-private").forEach((el) => {
      if (el.dataset.participant) {
        el.querySelectorAll("span, svg").forEach(child => child.style.display = "none")
        if (!el.querySelector(".privacy-placeholder")) {
          const placeholder = document.createElement("span")
          placeholder.className = "privacy-placeholder text-sm"
          placeholder.style.cssText = "opacity:0.4;font-style:italic;color:var(--text-faint)"
          placeholder.textContent = "Hidden"
          el.appendChild(placeholder)
        }
      } else {
        el.style.display = "none"
      }
    })

    // Reconnect observer after DOM changes are done
    this._observer?.observe(this.element, { childList: true, subtree: true })
  }
}
