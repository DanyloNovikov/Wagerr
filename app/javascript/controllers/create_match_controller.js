import { Controller } from "@hotwired/stimulus"
import { executeCreateDeposit, getWalletAccount } from "starknet/deposit"

const CURRENCY_PRESETS = {
  STRK: [0.1, 0.5, 1, 5, 10],
  USDC: [1, 5, 10, 25, 50],
  ETH:  [0.001, 0.005, 0.01, 0.05, 0.1]
}

// Fallback presets for tokens not in the hardcoded list
const DEFAULT_PRESETS = [0.1, 0.5, 1, 5, 10]


// Maps backend field keys to DOM targets/selectors
const FIELD_MAP = {
  game_slug:    { selector: '[data-field="game"]' },
  currency:     { selector: '[data-field="currency"]' },
  wager_amount: { target: "wagerInput" },
  in_game_name: { target: "inGameNameInput" }
}

export default class extends Controller {
  static targets = ["gameRadio", "currencyRadio", "currencyLabel", "currencySuffix",
                     "wagerInput", "inGameNameInput", "privateToggle",
                     "feeDisplay", "winningsDisplay", "wagerUsd", "feeUsd", "winningsUsd",
                     "status", "presets", "rulesDisplay", "rulesText",
                     "identifierLabel", "identifierHint"]

  connect() {
    this._onWagerInput = () => this.updateSummary()
    this.wagerInputTarget.addEventListener("input", this._onWagerInput)
    const firstRadio = this.currencyRadioTargets.find(r => r.checked)
    this.selectedCurrency = firstRadio?.value || "STRK"
    this.selectedDecimals = parseInt(firstRadio?.dataset.decimals || "18")
    this.prices = {}
    this.fetchPrices()
  }

  disconnect() {
    this.wagerInputTarget.removeEventListener("input", this._onWagerInput)
  }

  async fetchPrices() {
    try {
      const resp = await fetch("/prices")
      const data = await resp.json()
      for (const [symbol, usd] of Object.entries(data)) {
        if (usd) this.prices[symbol] = usd
      }
    } catch {
      // Prices unavailable — USD display stays hidden
    }
    this.updateSummary()
  }

  gameChanged() {
    const selected = this.gameRadioTargets.find(r => r.checked)
    if (!selected) return

    const rulesId = selected.dataset.rulesId
    if (rulesId && this.hasRulesDisplayTarget) {
      const rulesEl = document.getElementById(rulesId)
      this.rulesTextTarget.innerHTML = rulesEl ? rulesEl.innerHTML : ""
      this.rulesDisplayTarget.classList.remove("hidden")
    } else if (this.hasRulesDisplayTarget) {
      this.rulesDisplayTarget.classList.add("hidden")
    }

    // Update identifier label and hint based on selected game
    const label = selected.dataset.identifierLabel
    const hint = selected.dataset.identifierHint
    if (label && this.hasIdentifierLabelTarget) {
      this.identifierLabelTarget.textContent = ` ${label}`
    }
    if (hint && this.hasInGameNameInputTarget) {
      this.inGameNameInputTarget.placeholder = hint
    }
    if (hint && this.hasIdentifierHintTarget) {
      this.identifierHintTarget.textContent = `Must match your ${label || "in-game name"} exactly`
    }

    // Auto-fill from saved game defaults
    const slug = selected.value
    try {
      const defaults = JSON.parse(localStorage.getItem("starkzeal_game_defaults") || "{}")
      if (defaults[slug] && this.hasInGameNameInputTarget) {
        this.inGameNameInputTarget.value = defaults[slug]
      }
    } catch { /* ignore parse errors */ }
  }

  currencyChanged() {
    const selected = this.currencyRadioTargets.find(r => r.checked)
    if (!selected) return

    this.selectedCurrency = selected.value
    this.selectedDecimals = parseInt(selected.dataset.decimals)

    this.currencyLabelTarget.textContent = this.selectedCurrency
    this.currencySuffixTarget.textContent = this.selectedCurrency

    // Update presets
    const presets = CURRENCY_PRESETS[this.selectedCurrency] || DEFAULT_PRESETS
    const buttons = this.presetsTarget.querySelectorAll("button")
    buttons.forEach((btn, i) => {
      if (presets[i] !== undefined) {
        btn.dataset.amount = presets[i]
        btn.querySelector(".preset-amount").textContent = presets[i]
        btn.querySelector(".preset-currency").textContent = this.selectedCurrency
        btn.style.display = ""
      } else {
        btn.style.display = "none"
      }
    })

    this.wagerInputTarget.value = ""
    this.updateSummary()
  }

  setWager(event) {
    const amount = event.target.dataset.amount || event.currentTarget.dataset.amount
    this.wagerInputTarget.value = amount
    this.updateSummary()
  }

  formatUsd(value) {
    if (value < 0.01) return "<$0.01"
    return `~$${value.toFixed(2)}`
  }

  updateSummary() {
    const wager = parseFloat(this.wagerInputTarget.value) || 0
    const totalPot = wager * 2
    const fee = totalPot * 0.035
    const winnings = totalPot - fee
    const sym = this.selectedCurrency
    const price = this.prices[sym]

    this.feeDisplayTarget.textContent = fee > 0 ? `${fee.toFixed(4)} ${sym}` : "--"
    this.winningsDisplayTarget.textContent = winnings > 0 ? `${winnings.toFixed(4)} ${sym}` : "--"

    // USD conversions
    if (price && wager > 0) {
      this.wagerUsdTarget.textContent = this.formatUsd(wager * price)
      this.wagerUsdTarget.classList.remove("hidden")
      this.feeUsdTarget.textContent = this.formatUsd(fee * price)
      this.feeUsdTarget.classList.remove("hidden")
      this.winningsUsdTarget.textContent = this.formatUsd(winnings * price)
      this.winningsUsdTarget.classList.remove("hidden")
    } else {
      this.wagerUsdTarget.classList.add("hidden")
      this.feeUsdTarget.classList.add("hidden")
      this.winningsUsdTarget.classList.add("hidden")
    }
  }

  async submit() {
    this.clearErrors()

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      this.showStatus("Please connect your wallet first", "error")
      return
    }

    const account = getWalletAccount()
    if (!account) {
      this.showStatus("Wallet not detected. Install ArgentX or Braavos.", "error")
      return
    }

    const selectedGame = this.gameRadioTargets.find(r => r.checked)
    const wager = parseFloat(this.wagerInputTarget.value) || 0
    const wagerWei = wager > 0 ? BigInt(Math.round(wager * (10 ** this.selectedDecimals))).toString() : "0"
    const inGameName = this.inGameNameInputTarget.value.trim()
    const currency = this.selectedCurrency
    const isPrivate = this.hasPrivateToggleTarget && this.privateToggleTarget.checked

    // Step 1: Validate on backend + reserve match ID
    this.showStatus("Validating...", "loading")

    try {
      const validateResp = await fetch("/matches/validate", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({
          game_slug: selectedGame?.value || "",
          wager_amount_wei: wagerWei,
          in_game_name: inGameName,
          currency: currency,
          private: isPrivate,
        })
      })

      const validateData = await validateResp.json()

      if (!validateResp.ok) {
        this.handleFieldErrors(validateData.errors || { general: "Validation failed" })
        return
      }

      const { reserved_match_id, token: tokenData } = validateData

      if (!tokenData?.contract_address) {
        this.showStatus("Token not configured.", "error")
        return
      }

      // Step 2: Deposit on-chain FIRST
      this.showStatus("Approve deposit in your wallet...", "loading")

      const result = await executeCreateDeposit(account, tokenData.contract_address, reserved_match_id, wagerWei)
      const txHash = result.transaction_hash

      // Step 3: Create match in DB (only after successful deposit)
      this.showStatus("Deposit submitted! Creating match...", "loading")

      const createResp = await fetch("/matches", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({
          game_slug: selectedGame?.value || "",
          wager_amount_wei: wagerWei,
          in_game_name: inGameName,
          currency: currency,
          reserved_match_id: reserved_match_id,
          deposit_tx_hash: txHash,
          private: isPrivate,
        })
      })

      const createData = await createResp.json()

      if (createResp.ok) {
        this.showStatus("Match created! Redirecting...", "success")
        setTimeout(() => { Turbo.visit(`/matches/${createData.match.id}`) }, 1000)
      } else {
        this.showStatus("Match creation failed after deposit. Contact support.", "error")
      }
    } catch (error) {
      const msg = error.message || ""
      if (msg.includes("User abort") || msg.includes("rejected") || msg.includes("Cancel")) {
        this.showStatus("Deposit cancelled.", "error")
      } else {
        this.showStatus(`Deposit failed: ${msg || "Unknown error"}`, "error")
      }
    }
  }

  handleFieldErrors(errors) {
    let firstField = null

    for (const [field, message] of Object.entries(errors)) {
      const mapping = FIELD_MAP[field]
      if (!mapping) continue

      let el, container
      if (mapping.target) {
        el = this[`${mapping.target}Target`]
        container = el?.closest("[data-field]") || el?.parentElement?.parentElement || el?.parentElement
      } else if (mapping.selector) {
        container = this.element.querySelector(mapping.selector)
        el = container
      }
      if (!el || !container) continue

      // For inputs — subtle red border
      if (mapping.target) {
        el.style.borderColor = "rgba(218,55,60,0.6)"
        el.style.boxShadow = "0 0 0 1px rgba(218,55,60,0.15)"
        el.dataset.hasError = "true"
      }

      // For grid sections (game/currency) — tint the label red
      const label = container.querySelector("label:first-child")
      if (label && !mapping.target) {
        label.dataset.hasError = "true"
        label.style.color = "#DA373C"
      }

      // Error badge below the section
      const errorEl = document.createElement("div")
      errorEl.className = "field-error"
      errorEl.style.cssText = `
        display:inline-flex;align-items:center;gap:6px;
        margin-top:8px;padding:6px 12px;
        font-size:0.75rem;font-weight:500;
        color:#F87171;background:rgba(218,55,60,0.08);
        border:1px solid rgba(218,55,60,0.15);border-radius:6px;
        animation:fadeIn 0.25s ease;
      `
      errorEl.innerHTML = `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>${message}`
      container.appendChild(errorEl)

      if (!firstField) firstField = el
    }

    const firstMessage = errors.general || Object.values(errors)[0]
    this.showStatus(firstMessage, "error")

    if (firstField) firstField.scrollIntoView({ behavior: "smooth", block: "center" })
  }

  clearErrors() {
    this.statusTarget.classList.add("hidden")
    this.statusTarget.style.cssText = ""
    this.element.querySelectorAll("[data-has-error]").forEach(el => {
      el.style.borderColor = ""
      el.style.boxShadow = ""
      el.style.color = ""
      delete el.dataset.hasError
    })
    this.element.querySelectorAll(".field-error").forEach(el => el.remove())
  }

  showStatus(message, type) {
    const styles = {
      error:   { bg: "rgba(218,55,60,0.12)", border: "rgba(218,55,60,0.25)", color: "#DA373C", icon: "\u26A0" },
      success: { bg: "rgba(35,165,90,0.12)",  border: "rgba(35,165,90,0.25)",  color: "#23A55A", icon: "\u2714" },
      loading: { bg: "rgba(240,178,50,0.12)", border: "rgba(240,178,50,0.25)", color: "#F0B232", icon: "\u23F3" }
    }
    const s = styles[type] || styles.error
    const el = this.statusTarget
    el.innerHTML = `<span>${s.icon}</span> ${message}`
    el.style.cssText = `
      display:flex;align-items:center;justify-content:center;gap:0.5rem;
      padding:0.75rem 1rem;margin-top:1rem;font-size:0.875rem;font-weight:500;
      color:${s.color};background:${s.bg};
      border:1px solid ${s.border};border-radius:8px;
    `
    el.classList.remove("hidden")

    if (type === "error") {
      el.style.animation = "shake 0.4s ease-in-out"
      setTimeout(() => el.style.animation = "", 500)
    }
  }
}
