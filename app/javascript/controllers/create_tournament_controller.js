// create_tournament_controller.js
//
// Handles the tournament creation form on /create-tournament.
// Flow:
//   1. User fills in title, game, max participants, currency, entry fee,
//      prize pool model, and optional private toggle.
//   2. On submit: POST /tournaments/validate to check fields server-side.
//   3. On valid: POST /tournaments to create the tournament.
//   4. On success: redirect to the new tournament page via Turbo.visit().
//
// Expected HTML structure:
//   [data-controller="create-tournament"]
//     [data-create-tournament-target="titleInput"]
//     input[type=radio][data-create-tournament-target="gameRadio"]
//     input[type=radio][data-create-tournament-target="participantsRadio"]
//     input[type=radio][data-create-tournament-target="currencyRadio"]
//     [data-create-tournament-target="entryFeeInput"]
//     input[type=radio][data-create-tournament-target="prizeModelRadio"]
//     input[type=checkbox][data-create-tournament-target="privateToggle"]
//     [data-create-tournament-target="status"]

import { Controller } from "@hotwired/stimulus"

const CURRENCY_PRESETS = {
  STRK: [0.1, 0.5, 1, 5, 10],
  USDC: [1, 5, 10, 25, 50],
  ETH:  [0.001, 0.005, 0.01, 0.05, 0.1]
}
const DEFAULT_PRESETS = [0.1, 0.5, 1, 5, 10]

// Maps backend validation field keys to DOM selectors / targets
const FIELD_MAP = {
  title:            { target: "titleInput" },
  game_slug:        { selector: '[data-field="game_slug"]' },
  max_participants: { selector: '[data-field="max_participants"]' },
  currency:         { selector: '[data-field="currency"]' },
  entry_fee_wei:    { target: "entryFeeInput" },
  prize_pool_model: { selector: '[data-field="prize_pool_model"]' }
}

export default class extends Controller {
  static targets = [
    "titleInput",
    "gameRadio", "rulesDisplay", "rulesText",
    "participantsRadio", "maxParticipantsDisplay",
    "currencyRadio", "currencyLabel", "currencySuffix",
    "entryFeeInput", "entryFeeUsd", "entryFeeDisplay", "entryFeeUsdSummary",
    "prizeModelRadio", "prizePoolLabel", "prizePoolDisplay", "prizePoolUsd",
    "privateToggle",
    "presets",
    "status"
  ]

  connect() {
    this._onEntryFeeInput = () => this.updateSummary()
    this.entryFeeInputTarget.addEventListener("input", this._onEntryFeeInput)

    const firstCurrency = this.currencyRadioTargets.find(r => r.checked)
    this.selectedCurrency = firstCurrency?.value || "STRK"
    this.selectedDecimals = parseInt(firstCurrency?.dataset.decimals || "18")

    const firstParticipants = this.participantsRadioTargets.find(r => r.checked)
    this.selectedMaxParticipants = parseInt(firstParticipants?.value || "8")

    this.prices = {}
    this.fetchPrices()
    this.updateSummary()
  }

  disconnect() {
    this.entryFeeInputTarget.removeEventListener("input", this._onEntryFeeInput)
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
  }

  participantsChanged() {
    const selected = this.participantsRadioTargets.find(r => r.checked)
    if (!selected) return
    this.selectedMaxParticipants = parseInt(selected.value)
    if (this.hasMaxParticipantsDisplayTarget) {
      this.maxParticipantsDisplayTarget.textContent = this.selectedMaxParticipants
    }
    this.updateSummary()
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

    this.entryFeeInputTarget.value = ""
    this.updateSummary()
  }

  setEntryFee(event) {
    const amount = event.target.dataset.amount || event.currentTarget.dataset.amount
    this.entryFeeInputTarget.value = amount
    this.updateSummary()
  }

  prizeModelChanged() {
    this.updateSummary()
  }

  formatUsd(value) {
    if (value < 0.01) return "<$0.01"
    return `~$${value.toFixed(2)}`
  }

  updateSummary() {
    const entryFee = parseFloat(this.entryFeeInputTarget.value) || 0
    const sym = this.selectedCurrency
    const price = this.prices[sym]
    const maxPlayers = this.selectedMaxParticipants

    // Entry fee display
    if (this.hasEntryFeeDisplayTarget) {
      this.entryFeeDisplayTarget.textContent = entryFee > 0 ? `${entryFee} ${sym}` : "--"
    }

    // Max participants
    if (this.hasMaxParticipantsDisplayTarget) {
      this.maxParticipantsDisplayTarget.textContent = maxPlayers
    }

    // Prize pool calculation depends on model
    const commission = 0.035
    const selectedModel = this.prizeModelRadioTargets.find(r => r.checked)
    const isPooled = selectedModel?.value === "pooled"

    let prizeValue = 0
    let prizeLabel = ""

    if (isPooled) {
      // Pooled: all entry fees collected upfront, winner takes total minus commission
      const totalPool = entryFee * maxPlayers
      prizeValue = totalPool * (1 - commission)
      prizeLabel = "Total prize pool"
    } else {
      // Per Match: each match = 2x entry fee, winner gets match pot minus commission
      const matchPot = entryFee * 2
      prizeValue = matchPot * (1 - commission)
      prizeLabel = "Winner per match"
    }

    if (this.hasPrizePoolLabelTarget) {
      this.prizePoolLabelTarget.textContent = prizeLabel
    }

    if (this.hasPrizePoolDisplayTarget) {
      this.prizePoolDisplayTarget.textContent = entryFee > 0
        ? `${this.formatAmount(prizeValue)} ${sym}`
        : "--"
    }

    // USD conversions
    if (price && entryFee > 0) {
      this.entryFeeUsdTarget.textContent = this.formatUsd(entryFee * price)
      this.entryFeeUsdTarget.classList.remove("hidden")
      if (this.hasEntryFeeUsdSummaryTarget) {
        this.entryFeeUsdSummaryTarget.textContent = this.formatUsd(entryFee * price)
        this.entryFeeUsdSummaryTarget.classList.remove("hidden")
      }
      if (this.hasPrizePoolUsdTarget) {
        this.prizePoolUsdTarget.textContent = this.formatUsd(prizeValue * price)
        this.prizePoolUsdTarget.classList.remove("hidden")
      }
    } else {
      this.entryFeeUsdTarget.classList.add("hidden")
      if (this.hasEntryFeeUsdSummaryTarget) {
        this.entryFeeUsdSummaryTarget.classList.add("hidden")
      }
      if (this.hasPrizePoolUsdTarget) {
        this.prizePoolUsdTarget.classList.add("hidden")
      }
    }
  }

  escapeHtml(str) {
    const div = document.createElement("div")
    div.textContent = str
    return div.innerHTML
  }

  formatAmount(value) {
    // Clean display: no trailing zeros, max 4 decimal places
    if (value === 0) return "0"
    if (Number.isInteger(value)) return value.toString()
    const str = value.toFixed(4)
    return str.replace(/\.?0+$/, "")
  }

  async submit() {
    this.clearErrors()

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      this.showStatus("Please connect your wallet first", "error")
      return
    }

    const selectedGame = this.gameRadioTargets.find(r => r.checked)
    const selectedParticipants = this.participantsRadioTargets.find(r => r.checked)
    const selectedPrizeModel = this.prizeModelRadioTargets.find(r => r.checked)
    const entryFee = parseFloat(this.entryFeeInputTarget.value) || 0
    const entryFeeWei = entryFee > 0
      ? BigInt(Math.round(entryFee * (10 ** this.selectedDecimals))).toString()
      : "0"
    const title = this.titleInputTarget.value.trim()
    const currency = this.selectedCurrency
    const isPrivate = this.hasPrivateToggleTarget && this.privateToggleTarget.checked
    const maxParticipants = parseInt(selectedParticipants?.value || "8")
    const prizePoolModel = selectedPrizeModel?.value || "per_match"

    // Step 1: Validate on backend
    this.showStatus("Validating...", "loading")

    try {
      const validateResp = await fetch("/tournaments/validate", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({
          title,
          game_slug: selectedGame?.value || "",
          max_participants: maxParticipants,
          entry_fee_wei: entryFeeWei,
          currency,
          prize_pool_model: prizePoolModel,
          private: isPrivate
        })
      })

      const validateData = await validateResp.json()

      if (!validateResp.ok) {
        this.handleFieldErrors(validateData.errors || { general: "Validation failed" })
        return
      }

      // Step 2: Create tournament in DB
      this.showStatus("Creating tournament...", "loading")

      const createResp = await fetch("/tournaments", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${authToken}`
        },
        body: JSON.stringify({
          title,
          game_slug: selectedGame?.value || "",
          max_participants: maxParticipants,
          entry_fee_wei: entryFeeWei,
          currency,
          prize_pool_model: prizePoolModel,
          private: isPrivate
        })
      })

      const createData = await createResp.json()

      if (createResp.ok) {
        this.showStatus("Tournament created! Redirecting...", "success")
        setTimeout(() => {
          Turbo.visit(`/tournaments/${createData.tournament.id}`)
        }, 800)
      } else {
        const errors = createData.errors || { general: createData.error || "Failed to create tournament" }
        this.handleFieldErrors(errors)
      }
    } catch (error) {
      this.showStatus(`Error: ${error.message || "Unknown error"}`, "error")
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

      if (mapping.target) {
        el.style.borderColor = "rgba(218,55,60,0.6)"
        el.style.boxShadow = "0 0 0 1px rgba(218,55,60,0.15)"
        el.dataset.hasError = "true"
      }

      const label = container.querySelector("label:first-child")
      if (label && !mapping.target) {
        label.dataset.hasError = "true"
        label.style.color = "#DA373C"
      }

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
      errorEl.innerHTML = `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>${this.escapeHtml(message)}`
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
    el.innerHTML = `<span>${s.icon}</span> ${this.escapeHtml(message)}`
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
