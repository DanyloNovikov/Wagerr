// create_tournament_controller.js
//
// Handles the tournament creation form on /create-tournament.
// Flow:
//   1. User fills in title, game, max participants, currency, entry fee,
//      prize pool model, and optional private toggle.
//   2. On submit: POST /tournaments/validate to check fields server-side.
//   3. On valid: POST /tournaments to create the tournament.
//   4. On success: redirect to the new tournament page via Turbo.visit().

import { Controller } from "@hotwired/stimulus"
import {
  fetchPrices, formatUsd, formatAmount,
  showStatus, clearErrors, handleFieldErrors,
  updatePresetButtons
} from "helpers/form_helpers"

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
    this._loadPrices()
    this.updateSummary()
  }

  disconnect() {
    this.entryFeeInputTarget.removeEventListener("input", this._onEntryFeeInput)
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

    updatePresetButtons(this.presetsTarget, this.selectedCurrency)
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

  updateSummary() {
    const entryFee = parseFloat(this.entryFeeInputTarget.value) || 0
    const sym = this.selectedCurrency
    const price = this.prices[sym]
    const maxPlayers = this.selectedMaxParticipants

    if (this.hasEntryFeeDisplayTarget) {
      this.entryFeeDisplayTarget.textContent = entryFee > 0 ? `${entryFee} ${sym}` : "--"
    }

    if (this.hasMaxParticipantsDisplayTarget) {
      this.maxParticipantsDisplayTarget.textContent = maxPlayers
    }

    const commission = 0.035
    const selectedModel = this.prizeModelRadioTargets.find(r => r.checked)
    const isPooled = selectedModel?.value === "pooled"

    let prizeValue = 0
    let prizeLabel = ""

    if (isPooled) {
      const totalPool = entryFee * maxPlayers
      prizeValue = totalPool * (1 - commission)
      prizeLabel = "Total prize pool"
    } else {
      const matchPot = entryFee * 2
      prizeValue = matchPot * (1 - commission)
      prizeLabel = "Winner per match"
    }

    if (this.hasPrizePoolLabelTarget) {
      this.prizePoolLabelTarget.textContent = prizeLabel
    }

    if (this.hasPrizePoolDisplayTarget) {
      this.prizePoolDisplayTarget.textContent = entryFee > 0
        ? `${formatAmount(prizeValue)} ${sym}`
        : "--"
    }

    if (price && entryFee > 0) {
      this.entryFeeUsdTarget.textContent = formatUsd(entryFee * price)
      this.entryFeeUsdTarget.classList.remove("hidden")
      if (this.hasEntryFeeUsdSummaryTarget) {
        this.entryFeeUsdSummaryTarget.textContent = formatUsd(entryFee * price)
        this.entryFeeUsdSummaryTarget.classList.remove("hidden")
      }
      if (this.hasPrizePoolUsdTarget) {
        this.prizePoolUsdTarget.textContent = formatUsd(prizeValue * price)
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

  async submit() {
    clearErrors(this.element, this.statusTarget)

    const authToken = localStorage.getItem("starkzeal_token")
    if (!authToken) {
      showStatus(this.statusTarget, "Please connect your wallet first", "error")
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

    showStatus(this.statusTarget, "Validating...", "loading")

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
        handleFieldErrors(
          this.element, this.statusTarget, FIELD_MAP,
          (name) => this[`${name}Target`],
          validateData.errors || { general: "Validation failed" }
        )
        return
      }

      showStatus(this.statusTarget, "Creating tournament...", "loading")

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
        showStatus(this.statusTarget, "Tournament created! Redirecting...", "success")
        setTimeout(() => {
          Turbo.visit(`/tournaments/${createData.tournament.slug}`)
        }, 800)
      } else {
        const errors = createData.errors || { general: createData.error || "Failed to create tournament" }
        handleFieldErrors(
          this.element, this.statusTarget, FIELD_MAP,
          (name) => this[`${name}Target`],
          errors
        )
      }
    } catch (error) {
      showStatus(this.statusTarget, `Error: ${error.message || "Unknown error"}`, "error")
    }
  }
}
