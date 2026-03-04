import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["authenticated", "unauthenticated"]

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
    window.dispatchEvent(new CustomEvent("wallet:request-connect"))
  }
}
