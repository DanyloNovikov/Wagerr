import { Controller } from "@hotwired/stimulus"
import { executeJoinDeposit, getWalletAccount, confirmDeposit } from "starknet/deposit"

export default class extends Controller {
  static targets = ["form", "inGameName", "status", "joinButton", "showFormButton"]
  static values = {
    matchId: Number,
    tokenAddress: String,
    wagerWei: String,
    gameSlug: String
  }

  connect() {
    this._onWalletConnected = () => this.revealForm()
    window.addEventListener("wallet:connected", this._onWalletConnected)
  }

  disconnect() {
    window.removeEventListener("wallet:connected", this._onWalletConnected)
  }

  showForm() {
    const token = localStorage.getItem("starkzeal_token")
    if (!token) {
      // Trigger wallet connection via navbar controller
      const walletBtn = document.querySelector('[data-action="wallet#connectWallet"]')
      if (walletBtn) {
        walletBtn.click()
      }
      return
    }

    this.revealForm()
  }

  revealForm() {
    if (!this.hasFormTarget) return
    this.formTarget.classList.remove("hidden")
    if (this.hasShowFormButtonTarget) {
      this.showFormButtonTarget.disabled = true
      this.showFormButtonTarget.style.opacity = "0.5"
      this.showFormButtonTarget.style.pointerEvents = "none"
    }

    // Auto-fill from saved game defaults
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

  async join() {
    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      const walletBtn = document.querySelector('[data-action="wallet#connectWallet"]')
      if (walletBtn) walletBtn.click()
      return
    }

    const inGameName = this.hasInGameNameTarget ? this.inGameNameTarget.value.trim() : ""
    if (!inGameName) {
      this.showStatusMessage("Please enter your in-game name", "error")
      return
    }

    if (this.hasJoinButtonTarget) {
      this.joinButtonTarget.disabled = true
      this.joinButtonTarget.textContent = "Joining..."
    }

    try {
      // Step 1: Join match on backend
      this.showStatusMessage("Joining match...", "loading")

      const resp = await fetch(`/matches/${this.matchIdValue}/join`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({ in_game_name: inGameName })
      })

      const data = await resp.json()

      if (!resp.ok) {
        const msg = data.errors?.general || data.errors?.in_game_name || data.error || "Failed to join match"
        this.showStatusMessage(msg, "error")
        this.resetButton()
        return
      }

      // Step 2: Deposit on-chain
      const account = getWalletAccount()
      if (!account) {
        this.showStatusMessage("Joined! Connect wallet to deposit.", "success")
        setTimeout(() => window.location.reload(), 1500)
        return
      }

      this.showStatusMessage("Approve deposit in your wallet...", "loading")

      const result = await executeJoinDeposit(
        account,
        this.tokenAddressValue,
        this.matchIdValue,
        this.wagerWeiValue
      )

      const txHash = result.transaction_hash

      // Step 3: Confirm deposit with backend
      this.showStatusMessage("Deposit submitted! Confirming...", "loading")
      await confirmDeposit(this.matchIdValue, txHash, authToken)

      this.showStatusMessage("Deposit confirmed!", "success")
      setTimeout(() => window.location.reload(), 1000)
    } catch (error) {
      if (error.message?.includes("User abort") || error.message?.includes("rejected")) {
        this.showStatusMessage("Deposit skipped. You can deposit later.", "error")
        setTimeout(() => window.location.reload(), 2000)
      } else {
        this.showStatusMessage(`Error: ${error.message || "Unknown error"}`, "error")
        this.resetButton()
      }
    }
  }

  resetButton() {
    if (this.hasJoinButtonTarget) {
      this.joinButtonTarget.disabled = false
      this.joinButtonTarget.textContent = "Join & Deposit"
    }
  }

  showStatusMessage(message, type) {
    if (!this.hasStatusTarget) return
    const colors = {
      error: "#F87171",
      success: "#23A55A",
      loading: "#F0B232"
    }
    this.statusTarget.textContent = message
    this.statusTarget.style.cssText = `color:${colors[type] || colors.error};font-size:0.8rem;margin-top:0.5rem;`
    this.statusTarget.classList.remove("hidden")
  }
}
