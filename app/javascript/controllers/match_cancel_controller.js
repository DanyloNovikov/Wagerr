import { Controller } from "@hotwired/stimulus"
import { confirmModal } from "helpers/confirm_modal"

function escapeHtml(str) {
  const div = document.createElement("div")
  div.textContent = str
  return div.innerHTML
}

function fetchWithTimeout(url, options = {}, timeoutMs = 15000) {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  return fetch(url, { ...options, signal: controller.signal }).finally(() => clearTimeout(timer))
}

export default class extends Controller {
  static targets = ["button", "status"]
  static values = { matchId: String }

  connect() {
    const myAddress = localStorage.getItem("starkzeal_address")
    const creatorAddress = this.element.dataset.participant
    if (myAddress && creatorAddress && myAddress.toLowerCase() === creatorAddress.toLowerCase()) {
      this.element.classList.remove("hidden")
    }
  }

  async cancel() {
    if (this.submitting) return
    if (!await confirmModal("Are you sure you want to cancel this match? Deposits will be refunded.", { confirm: "Cancel Match", variant: "danger" })) return

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      this.showStatus("Please connect your wallet first", "error")
      return
    }

    this.submitting = true
    this.buttonTarget.disabled = true
    this.showStatus("Cancelling match...", "loading")

    try {
      const resp = await fetchWithTimeout(`/matches/${this.matchIdValue}/cancel`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        }
      })

      const data = await resp.json()

      if (resp.ok) {
        this.showStatus("Match cancelled. Deposits will be refunded.", "success")
        this.buttonTarget.style.display = "none"
      } else {
        const msg = data.errors?.general || data.error || "Cancel failed"
        this.showStatus(msg, "error")
        this.buttonTarget.disabled = false
      }
    } catch (error) {
      this.showStatus(`Error: ${error.message}`, "error")
      this.buttonTarget.disabled = false
    } finally {
      this.submitting = false
    }
  }

  showStatus(message, type) {
    const colors = {
      error:   { bg: "rgba(218,55,60,0.12)", border: "rgba(218,55,60,0.25)", color: "#DA373C", icon: "\u26A0" },
      success: { bg: "rgba(35,165,90,0.12)",  border: "rgba(35,165,90,0.25)",  color: "#23A55A", icon: "\u2714" },
      loading: { bg: "rgba(240,178,50,0.12)", border: "rgba(240,178,50,0.25)", color: "#F0B232", icon: "\u23F3" }
    }
    const s = colors[type] || colors.error
    const el = this.statusTarget
    el.innerHTML = `<span>${s.icon}</span> ${escapeHtml(message)}`
    el.style.cssText = `
      display:flex;align-items:center;gap:0.5rem;
      padding:0.75rem 1rem;margin-top:0.75rem;font-size:0.8rem;font-weight:500;
      color:${s.color};background:${s.bg};
      border:1px solid ${s.border};border-radius:8px;
    `
    el.classList.remove("hidden")
  }
}
