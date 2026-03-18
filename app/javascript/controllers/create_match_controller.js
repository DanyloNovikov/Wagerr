import { Controller } from "@hotwired/stimulus"
import { executeCreateDeposit, getWalletAccount } from "starknet/deposit"
import {
  fetchPrices, formatUsd,
  showStatus, clearErrors, handleFieldErrors,
  updatePresetButtons
} from "helpers/form_helpers"

function fetchWithTimeout(url, options = {}, timeoutMs = 15000) {
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), timeoutMs)
  return fetch(url, { ...options, signal: controller.signal }).finally(() => clearTimeout(timer))
}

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
                     "identifierLabel", "identifierHint",
                     "restrictionsSection", "restrictionsToggle", "restrictionMin", "restrictionMax",
                     "minLabel", "maxLabel"]

  connect() {
    this._onWagerInput = () => this.updateSummary()
    this.wagerInputTarget.addEventListener("input", this._onWagerInput)
    const firstRadio = this.currencyRadioTargets.find(r => r.checked)
    this.selectedCurrency = firstRadio?.value || "STRK"
    this.selectedDecimals = parseInt(firstRadio?.dataset.decimals || "18")
    this.prices = {}
    this._loadPrices()
  }

  disconnect() {
    this.wagerInputTarget.removeEventListener("input", this._onWagerInput)
  }

  async _loadPrices() {
    this.prices = await fetchPrices()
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

    const providerType = selected.dataset.providerType
    if (this.hasMinLabelTarget && this.hasMaxLabelTarget) {
      if (providerType === "supercell") {
        this.minLabelTarget.textContent = "Min Trophies"
        this.maxLabelTarget.textContent = "Max Trophies"
      } else {
        this.minLabelTarget.textContent = "Min Rating"
        this.maxLabelTarget.textContent = "Max Rating"
      }
    }

    const slug = selected.value
    try {
      const defaults = JSON.parse(localStorage.getItem("starkzeal_game_defaults") || "{}")
      if (defaults[slug] && this.hasInGameNameInputTarget) {
        this.inGameNameInputTarget.value = defaults[slug]
      }
    } catch { /* ignore */ }
  }

  toggleRestrictions() {
    if (!this.hasRestrictionsSectionTarget) return
    const hidden = this.restrictionsSectionTarget.classList.toggle("hidden")
    if (this.hasRestrictionsToggleTarget) {
      this.restrictionsToggleTarget.textContent = hidden ? "+" : "−"
    }
  }

  currencyChanged() {
    const selected = this.currencyRadioTargets.find(r => r.checked)
    if (!selected) return

    this.selectedCurrency = selected.value
    this.selectedDecimals = parseInt(selected.dataset.decimals)
    this.currencyLabelTarget.textContent = this.selectedCurrency
    this.currencySuffixTarget.textContent = this.selectedCurrency

    updatePresetButtons(this.presetsTarget, this.selectedCurrency)
    this.wagerInputTarget.value = ""
    this.updateSummary()
  }

  setWager(event) {
    const amount = event.target.dataset.amount || event.currentTarget.dataset.amount
    this.wagerInputTarget.value = amount
    this.updateSummary()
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

    if (price && wager > 0) {
      this.wagerUsdTarget.textContent = formatUsd(wager * price)
      this.wagerUsdTarget.classList.remove("hidden")
      this.feeUsdTarget.textContent = formatUsd(fee * price)
      this.feeUsdTarget.classList.remove("hidden")
      this.winningsUsdTarget.textContent = formatUsd(winnings * price)
      this.winningsUsdTarget.classList.remove("hidden")
    } else {
      this.wagerUsdTarget.classList.add("hidden")
      this.feeUsdTarget.classList.add("hidden")
      this.winningsUsdTarget.classList.add("hidden")
    }
  }

  async submit() {
    if (this.submitting) return
    this.submitting = true

    clearErrors(this.element, this.statusTarget)

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      showStatus(this.statusTarget, "Please connect your wallet first", "error")
      this.submitting = false
      return
    }

    const account = getWalletAccount()
    if (!account) {
      showStatus(this.statusTarget, "Wallet not detected. Install ArgentX or Braavos.", "error")
      this.submitting = false
      return
    }

    const selectedGame = this.gameRadioTargets.find(r => r.checked)
    const wager = parseFloat(this.wagerInputTarget.value) || 0
    const wagerWei = wager > 0 ? BigInt(Math.round(wager * (10 ** this.selectedDecimals))).toString() : "0"
    const inGameName = this.inGameNameInputTarget.value.trim()
    const currency = this.selectedCurrency
    const isPrivate = this.hasPrivateToggleTarget && this.privateToggleTarget.checked

    const restrictions = {}
    const minVal = this.hasRestrictionMinTarget ? parseInt(this.restrictionMinTarget.value) : NaN
    const maxVal = this.hasRestrictionMaxTarget ? parseInt(this.restrictionMaxTarget.value) : NaN
    const providerType = selectedGame?.dataset.providerType
    if (providerType === "supercell") {
      if (!isNaN(minVal) && minVal > 0) restrictions.min_trophies = minVal
      if (!isNaN(maxVal) && maxVal > 0) restrictions.max_trophies = maxVal
    } else {
      if (!isNaN(minVal) && minVal > 0) restrictions.min_rating = minVal
      if (!isNaN(maxVal) && maxVal > 0) restrictions.max_rating = maxVal
    }
    const opponentRestrictions = Object.keys(restrictions).length > 0 ? restrictions : undefined

    showStatus(this.statusTarget, "Validating...", "loading")

    try {
      const validateResp = await fetchWithTimeout("/matches/validate", {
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
          opponent_restrictions: opponentRestrictions,
        })
      })

      const validateData = await validateResp.json()

      if (validateResp.status === 401) {
        localStorage.removeItem("starkzeal_token")
        localStorage.removeItem("starkzeal_address")
        window.dispatchEvent(new CustomEvent("wallet:request-connect"))
        showStatus(this.statusTarget, "Session expired. Please reconnect your wallet.", "error")
        return
      }

      if (!validateResp.ok) {
        handleFieldErrors(
          this.element, this.statusTarget, FIELD_MAP,
          (name) => this[`${name}Target`],
          validateData.errors || { general: "Validation failed" }
        )
        return
      }

      const { reserved_match_id, token: tokenData } = validateData

      if (!tokenData?.contract_address) {
        showStatus(this.statusTarget, "Token not configured.", "error")
        return
      }

      showStatus(this.statusTarget, "Approve deposit in your wallet...", "loading")

      const result = await executeCreateDeposit(account, tokenData.contract_address, reserved_match_id, wagerWei)
      const txHash = result.transaction_hash

      showStatus(this.statusTarget, "Deposit submitted! Creating match...", "loading")

      const createResp = await fetchWithTimeout("/matches", {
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
          opponent_restrictions: opponentRestrictions,
        })
      }, 30000)

      const createData = await createResp.json()

      if (createResp.status === 401) {
        localStorage.removeItem("starkzeal_token")
        localStorage.removeItem("starkzeal_address")
        window.dispatchEvent(new CustomEvent("wallet:request-connect"))
        showStatus(this.statusTarget, "Session expired. Please reconnect your wallet.", "error")
        return
      }

      if (createResp.ok) {
        showStatus(this.statusTarget, "Match created! Redirecting...", "success")
        setTimeout(() => { Turbo.visit(`/matches/${createData.match.slug}`) }, 1000)
      } else {
        showStatus(this.statusTarget, "Match creation failed after deposit. Contact support.", "error")
      }
    } catch (error) {
      const msg = error.message || ""
      if (msg.includes("User abort") || msg.includes("rejected") || msg.includes("Cancel")) {
        showStatus(this.statusTarget, "Deposit cancelled.", "error")
      } else {
        showStatus(this.statusTarget, `Deposit failed: ${msg || "Unknown error"}`, "error")
      }
    } finally {
      this.submitting = false
    }
  }
}
