// Shared form helpers used by create-match and create-tournament controllers.

export const CURRENCY_PRESETS = {
  STRK: [10, 25, 50, 100, 250],
  USDC: [1, 5, 10, 25, 50],
  ETH:  [0.001, 0.005, 0.01, 0.05, 0.1]
}
export const DEFAULT_PRESETS = [0.1, 0.5, 1, 5, 10]

export function escapeHtml(str) {
  const div = document.createElement("div")
  div.textContent = str
  return div.innerHTML
}

export function formatUsd(value) {
  if (value < 0.01) return "<$0.01"
  return `~$${value.toFixed(2)}`
}

export function formatAmount(value) {
  if (value === 0) return "0"
  if (Number.isInteger(value)) return value.toString()
  const str = value.toFixed(4)
  return str.replace(/\.?0+$/, "")
}

/**
 * Fetch token prices from /prices endpoint.
 * @returns {Promise<Object>} Map of symbol → USD price
 */
export async function fetchPrices() {
  try {
    const resp = await fetch("/prices")
    const data = await resp.json()
    const prices = {}
    for (const [symbol, usd] of Object.entries(data)) {
      if (usd) prices[symbol] = usd
    }
    return prices
  } catch {
    return {}
  }
}

/**
 * Show a status message in the given target element.
 * @param {HTMLElement} el - The status target element
 * @param {string} message - Message to display
 * @param {string} type - "error" | "success" | "loading"
 */
export function showStatus(el, message, type) {
  const styles = {
    error:   { bg: "rgba(218,55,60,0.12)", border: "rgba(218,55,60,0.25)", color: "#DA373C", icon: "\u26A0" },
    success: { bg: "rgba(35,165,90,0.12)",  border: "rgba(35,165,90,0.25)",  color: "#23A55A", icon: "\u2714" },
    loading: { bg: "rgba(240,178,50,0.12)", border: "rgba(240,178,50,0.25)", color: "#F0B232", icon: "\u23F3" }
  }
  const s = styles[type] || styles.error
  el.innerHTML = `<span>${s.icon}</span> ${escapeHtml(message)}`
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

/**
 * Clear all field errors and status from a form container.
 * @param {HTMLElement} container - The controller's root element
 * @param {HTMLElement} statusEl - The status target element
 */
export function clearErrors(container, statusEl) {
  statusEl.classList.add("hidden")
  statusEl.style.cssText = ""
  container.querySelectorAll("[data-has-error]").forEach(el => {
    el.style.borderColor = ""
    el.style.boxShadow = ""
    el.style.color = ""
    delete el.dataset.hasError
  })
  container.querySelectorAll(".field-error").forEach(el => el.remove())
}

/**
 * Display field-level validation errors from a server response.
 * @param {HTMLElement} container - The controller's root element
 * @param {HTMLElement} statusEl - The status target element
 * @param {Object} fieldMap - Maps field names to { target, selector } for DOM lookup
 * @param {Object} targetLookup - Function(targetName) that returns the target element
 * @param {Object} errors - Map of field → message
 */
export function handleFieldErrors(container, statusEl, fieldMap, targetLookup, errors) {
  let firstField = null

  for (const [field, message] of Object.entries(errors)) {
    const mapping = fieldMap[field]
    if (!mapping) continue

    let el, fieldContainer
    if (mapping.target) {
      el = targetLookup(mapping.target)
      fieldContainer = el?.closest("[data-field]") || el?.parentElement?.parentElement || el?.parentElement
    } else if (mapping.selector) {
      fieldContainer = container.querySelector(mapping.selector)
      el = fieldContainer
    }
    if (!el || !fieldContainer) continue

    if (mapping.target) {
      el.style.borderColor = "rgba(218,55,60,0.6)"
      el.style.boxShadow = "0 0 0 1px rgba(218,55,60,0.15)"
      el.dataset.hasError = "true"
    }

    const label = fieldContainer.querySelector("label:first-child, legend:first-child")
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
    errorEl.innerHTML = `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>${escapeHtml(message)}`
    fieldContainer.appendChild(errorEl)

    if (!firstField) firstField = el
  }

  const firstMessage = errors.general || Object.values(errors)[0]
  showStatus(statusEl, firstMessage, "error")

  if (firstField) firstField.scrollIntoView({ behavior: "smooth", block: "center" })
}

/**
 * Update currency preset buttons to match the selected currency.
 * @param {HTMLElement} presetsContainer - The presets container element
 * @param {string} currency - Selected currency code
 */
export function updatePresetButtons(presetsContainer, currency) {
  const presets = CURRENCY_PRESETS[currency] || DEFAULT_PRESETS
  const buttons = presetsContainer.querySelectorAll("button")
  buttons.forEach((btn, i) => {
    if (presets[i] !== undefined) {
      btn.dataset.amount = presets[i]
      btn.querySelector(".preset-amount").textContent = presets[i]
      btn.querySelector(".preset-currency").textContent = currency
      btn.style.display = ""
    } else {
      btn.style.display = "none"
    }
  })
}
