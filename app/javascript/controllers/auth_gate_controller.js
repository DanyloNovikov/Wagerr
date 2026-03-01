import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["authenticated", "unauthenticated"]

  connect() {
    this.checkAuth()
    window.addEventListener("wallet:connected", () => this.checkAuth())
    window.addEventListener("wallet:disconnected", () => this.checkAuth())
  }

  disconnect() {
    window.removeEventListener("wallet:connected", () => this.checkAuth())
    window.removeEventListener("wallet:disconnected", () => this.checkAuth())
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
    if (this.hasAuthenticatedTarget) {
      this.authenticatedTarget.classList.remove("hidden")
    }
    if (this.hasUnauthenticatedTarget) {
      this.unauthenticatedTarget.classList.add("hidden")
    }
  }

  showUnauthenticated() {
    if (this.hasAuthenticatedTarget) {
      this.authenticatedTarget.classList.add("hidden")
    }
    if (this.hasUnauthenticatedTarget) {
      this.unauthenticatedTarget.classList.remove("hidden")
    }
  }

  connectWallet() {
    document.querySelector("[data-action*='wallet#connectWallet']")?.click()
  }
}
