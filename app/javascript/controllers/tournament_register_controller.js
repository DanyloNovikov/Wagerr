// tournament_register_controller.js
//
// Handles registration for a tournament on the show page.
// Checks auth state on connect and reveals the appropriate panel.
// Checks localStorage to detect if the user is already registered
// (populated after a successful registration).
//
// Flow:
//   1. On connect: check auth state and set panel visibility.
//   2. User enters in-game name, clicks "Register Now".
//   3. POST /tournaments/:id/register with JWT auth.
//   4. On success: show the "registered" confirmation panel.
//      The Turbo Stream broadcast from the server will update the
//      participants list and bracket in real time.
//
// Expected HTML structure:
//   [data-controller="tournament-register"]
//   [data-tournament-register-tournament-id-value]
//   [data-tournament-register-game-slug-value]
//     [data-tournament-register-target="unauthenticated"]
//     [data-tournament-register-target="authenticated"]
//       [data-tournament-register-target="inGameName"]
//       [data-tournament-register-target="registerButton"]
//       [data-tournament-register-target="status"]
//     [data-tournament-register-target="registered"]

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["unauthenticated", "authenticated", "registered", "inGameName", "registerButton", "status"]
  static values = {
    tournamentId: Number,
    gameSlug: String
  }

  connect() {
    this._onConnected = () => this.checkAuth()
    this._onDisconnected = () => this.checkAuth()
    window.addEventListener("wallet:connected", this._onConnected)
    window.addEventListener("wallet:disconnected", this._onDisconnected)
    this.checkAuth()
  }

  disconnect() {
    window.removeEventListener("wallet:connected", this._onConnected)
    window.removeEventListener("wallet:disconnected", this._onDisconnected)
  }

  checkAuth() {
    const token = localStorage.getItem("starkzeal_token")
    if (token) {
      this.showAuthenticated()
    } else {
      this.showUnauthenticated()
    }
  }

  showAuthenticated() {
    if (this.hasUnauthenticatedTarget) this.unauthenticatedTarget.classList.add("hidden")

    // Check if already registered (stored in localStorage after successful registration)
    const registered = this.isAlreadyRegistered()
    if (registered) {
      this.showRegistered()
      return
    }

    if (this.hasAuthenticatedTarget) this.authenticatedTarget.classList.remove("hidden")
    if (this.hasRegisteredTarget) this.registeredTarget.classList.add("hidden")

    // Auto-fill in-game name from saved game defaults
    if (this.hasInGameNameTarget && !this.inGameNameTarget.value) {
      try {
        const defaults = JSON.parse(localStorage.getItem("starkzeal_game_defaults") || "{}")
        const slug = this.gameSlugValue
        if (slug && defaults[slug]) {
          this.inGameNameTarget.value = defaults[slug]
        }
      } catch { /* ignore */ }
    }
  }

  showUnauthenticated() {
    if (this.hasAuthenticatedTarget) this.authenticatedTarget.classList.add("hidden")
    if (this.hasRegisteredTarget) this.registeredTarget.classList.add("hidden")
    if (this.hasUnauthenticatedTarget) this.unauthenticatedTarget.classList.remove("hidden")
  }

  showRegistered() {
    if (this.hasAuthenticatedTarget) this.authenticatedTarget.classList.add("hidden")
    if (this.hasUnauthenticatedTarget) this.unauthenticatedTarget.classList.add("hidden")
    if (this.hasRegisteredTarget) this.registeredTarget.classList.remove("hidden")
  }

  isAlreadyRegistered() {
    try {
      const key = `starkzeal_tournament_registered_${this.tournamentIdValue}`
      return localStorage.getItem(key) === "true"
    } catch {
      return false
    }
  }

  connectWallet() {
    window.dispatchEvent(new CustomEvent("wallet:request-connect"))
  }

  async register() {
    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      window.dispatchEvent(new CustomEvent("wallet:request-connect"))
      return
    }

    const inGameName = this.hasInGameNameTarget ? this.inGameNameTarget.value.trim() : ""
    if (!inGameName) {
      this.showStatusMessage("Please enter your in-game name", "error")
      return
    }

    if (this.hasRegisterButtonTarget) {
      this.registerButtonTarget.disabled = true
      this.registerButtonTarget.textContent = "Registering..."
    }

    try {
      this.showStatusMessage("Registering...", "loading")

      const resp = await fetch(`/tournaments/${this.tournamentIdValue}/register`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({ in_game_name: inGameName })
      })

      const data = await resp.json()

      if (!resp.ok) {
        const msg = data.errors?.general || data.errors?.in_game_name || data.error || "Registration failed"
        this.showStatusMessage(msg, "error")
        this.resetButton()
        return
      }

      // Save in-game name to game defaults for future use
      try {
        const slug = this.gameSlugValue
        if (slug && inGameName) {
          const defaults = JSON.parse(localStorage.getItem("starkzeal_game_defaults") || "{}")
          defaults[slug] = inGameName
          localStorage.setItem("starkzeal_game_defaults", JSON.stringify(defaults))
        }
      } catch { /* ignore */ }

      // Mark as registered in localStorage so the panel shows correctly on reload
      try {
        const key = `starkzeal_tournament_registered_${this.tournamentIdValue}`
        localStorage.setItem(key, "true")
      } catch { /* ignore */ }

      this.showRegistered()
    } catch (error) {
      this.showStatusMessage(`Error: ${error.message || "Unknown error"}`, "error")
      this.resetButton()
    }
  }

  resetButton() {
    if (this.hasRegisterButtonTarget) {
      this.registerButtonTarget.disabled = false
      this.registerButtonTarget.textContent = "Register Now"
    }
  }

  showStatusMessage(message, type) {
    if (!this.hasStatusTarget) return
    const colors = {
      error:   "#F87171",
      success: "#23A55A",
      loading: "#F0B232"
    }
    this.statusTarget.textContent = message
    this.statusTarget.style.cssText = `color:${colors[type] || colors.error};font-size:0.8rem;margin-top:0.5rem;`
    this.statusTarget.classList.remove("hidden")
  }
}
