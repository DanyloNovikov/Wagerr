import { Controller } from "@hotwired/stimulus"
import { executeJoinDeposit, getWalletAccount } from "starknet/deposit"

function fetchWithTimeout(url, options = {}, timeoutMs = 15000) {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  return fetch(url, { ...options, signal: controller.signal }).finally(() => clearTimeout(timer))
}

export default class extends Controller {
  static targets = ["form", "inGameName", "status", "joinButton", "showFormButton"]
  static values = {
    matchId: Number,
    matchSlug: String,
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
      window.dispatchEvent(new CustomEvent("wallet:request-connect"))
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
    if (this.submitting) return
    this.submitting = true

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      window.dispatchEvent(new CustomEvent("wallet:request-connect"))
      this.submitting = false
      return
    }

    const inGameName = this.hasInGameNameTarget ? this.inGameNameTarget.value.trim() : ""
    if (!inGameName) {
      this.showStatusMessage("Please enter your in-game name", "error")
      this.submitting = false
      return
    }

    if (this.hasJoinButtonTarget) {
      this.joinButtonTarget.disabled = true
      this.joinButtonTarget.textContent = "Joining..."
    }

    try {
      // Step 1: Validate join eligibility and player existence
      this.showStatusMessage("Validating player...", "loading")

      const validateResp = await fetchWithTimeout(`/matches/${this.matchSlugValue}/validate_join`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({ in_game_name: inGameName })
      })

      const validateData = await validateResp.json()

      if (validateResp.status === 401) {
        localStorage.removeItem("starkzeal_token")
        localStorage.removeItem("starkzeal_address")
        window.dispatchEvent(new CustomEvent("wallet:request-connect"))
        this.showStatusMessage("Session expired. Please reconnect your wallet.", "error")
        this.resetButton()
        return
      }

      if (!validateResp.ok) {
        const msg = validateData.errors?.in_game_name || validateData.errors?.general || validateData.error || "Validation failed"
        this.showStatusMessage(msg, "error")
        this.resetButton()
        return
      }

      // Step 2: Deposit on-chain (before joining)
      const account = getWalletAccount()
      if (!account) {
        this.showStatusMessage("Connect your wallet to deposit.", "error")
        this.resetButton()
        return
      }

      this.showStatusMessage("Approve deposit in your wallet...", "loading")

      let txHash
      try {
        const result = await executeJoinDeposit(
          account,
          this.tokenAddressValue,
          this.matchIdValue,
          this.wagerWeiValue
        )
        txHash = result.transaction_hash
      } catch (depositError) {
        if (depositError.message?.includes("User abort") || depositError.message?.includes("rejected")) {
          this.showStatusMessage("Deposit was cancelled.", "error")
        } else {
          this.showStatusMessage("Deposit was not successful.", "error")
        }
        this.resetButton()
        return
      }

      // Step 3: Join match with deposit tx hash
      this.showStatusMessage("Joining match...", "loading")

      const joinResp = await fetchWithTimeout(`/matches/${this.matchSlugValue}/join`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({ in_game_name: inGameName, deposit_tx_hash: txHash })
      }, 30000)

      const joinData = await joinResp.json()

      if (joinResp.status === 401) {
        localStorage.removeItem("starkzeal_token")
        localStorage.removeItem("starkzeal_address")
        window.dispatchEvent(new CustomEvent("wallet:request-connect"))
        this.showStatusMessage("Session expired. Please reconnect your wallet.", "error")
        this.resetButton()
        return
      }

      if (!joinResp.ok) {
        const msg = joinData.errors?.in_game_name || joinData.errors?.general || joinData.error || "Failed to join match"
        this.showStatusMessage(msg, "error")
        this.resetButton()
        return
      }

      this.showStatusMessage("Joined successfully!", "success")
      setTimeout(() => Turbo.visit(window.location.href, { action: "replace" }), 1000)
    } catch (error) {
      console.error("[MatchJoinController] Unexpected error:", error)
      this.showStatusMessage("An unexpected error occurred. Please try again.", "error")
      this.resetButton()
    } finally {
      this.submitting = false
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
