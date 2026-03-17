import { Controller } from "@hotwired/stimulus"
import { executeCreateDeposit, executeJoinDeposit, getWalletAccount, ensureWalletAccount, confirmDeposit } from "starknet/deposit"

export default class extends Controller {
  static targets = ["status", "button"]
  static values = {
    matchId: Number,
    matchSlug: String,
    tokenAddress: String,
    wagerWei: String,
    role: String,
    userAddress: String
  }

  connect() {
    const myAddress = localStorage.getItem("starkzeal_address")
    const isMe = myAddress && this.userAddressValue && myAddress.toLowerCase() === this.userAddressValue.toLowerCase()

    if (isMe && this.hasButtonTarget) {
      // Highlight and scroll to the deposit button
      this.buttonTarget.classList.add("pulse-glow")
      this._scrollTimer = setTimeout(() => {
        this.buttonTarget.scrollIntoView({ behavior: "smooth", block: "center" })
      }, 300)
    } else if (!isMe) {
      // Hide deposit button for other players
      this.element.classList.add("hidden")
    }
  }

  disconnect() {
    clearTimeout(this._scrollTimer)
  }

  async deposit() {
    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      this.showStatus("Please connect your wallet first", "error")
      return
    }

    let account = getWalletAccount()
    if (!account) {
      // Wallet not yet enabled — try enabling it
      account = await ensureWalletAccount()
    }
    if (!account) {
      this.showStatus("No wallet detected. Install ArgentX or Braavos.", "error")
      return
    }

    if (this.hasButtonTarget) {
      this.buttonTarget.disabled = true
      this.buttonTarget.textContent = "Processing..."
    }

    this.showStatus("Approve deposit in your wallet...", "loading")

    try {
      const executeFn = this.roleValue === "creator" ? executeCreateDeposit : executeJoinDeposit
      const result = await executeFn(
        account,
        this.tokenAddressValue,
        this.matchIdValue,
        this.wagerWeiValue
      )

      const txHash = result.transaction_hash
      this.showStatus("Deposit submitted! Confirming...", "loading")

      await confirmDeposit(this.matchSlugValue, txHash, authToken)

      this.showStatus("Deposit confirmed!", "success")
    } catch (error) {
      if (error.message?.includes("User abort") || error.message?.includes("rejected")) {
        this.showStatus("Deposit cancelled.", "error")
      } else {
        this.showStatus(`Deposit failed: ${error.message || "Unknown error"}`, "error")
      }
      this.resetButton()
    }
  }

  resetButton() {
    if (this.hasButtonTarget) {
      this.buttonTarget.disabled = false
      this.buttonTarget.textContent = "Complete Deposit"
    }
  }

  showStatus(message, type) {
    if (!this.hasStatusTarget) return
    const colors = { error: "#F87171", success: "#23A55A", loading: "#F0B232" }
    this.statusTarget.textContent = message
    this.statusTarget.style.cssText = `color:${colors[type] || colors.error};font-size:0.8rem;margin-top:0.5rem;`
    this.statusTarget.classList.remove("hidden")
  }
}
