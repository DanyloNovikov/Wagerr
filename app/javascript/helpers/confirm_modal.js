/**
 * Custom confirm modal that replaces browser's native confirm().
 * Returns a Promise<boolean>.
 *
 * Usage:
 *   import { confirmModal } from "helpers/confirm_modal"
 *   if (await confirmModal("Are you sure?")) { ... }
 *   if (await confirmModal("Delete?", { confirm: "Delete", variant: "danger" })) { ... }
 */

let activeModal = null

export function confirmModal(message, { confirm = "Confirm", cancel = "Cancel", variant = "default" } = {}) {
  // If a modal is already open, resolve it as false and replace
  if (activeModal) {
    activeModal.resolve(false)
    activeModal.el.remove()
  }

  return new Promise((resolve) => {
    const overlay = document.createElement("div")
    overlay.className = "confirm-overlay"

    const modal = document.createElement("div")
    modal.className = "confirm-modal"
    modal.setAttribute("role", "dialog")
    modal.setAttribute("aria-modal", "true")
    modal.setAttribute("aria-label", message || "Confirmation")

    const msg = document.createElement("p")
    msg.className = "confirm-modal-message"
    msg.textContent = message

    const actions = document.createElement("div")
    actions.className = "confirm-modal-actions"

    const cancelBtn = document.createElement("button")
    cancelBtn.className = "confirm-modal-btn confirm-modal-btn--cancel"
    cancelBtn.textContent = cancel

    const confirmBtn = document.createElement("button")
    confirmBtn.className = `confirm-modal-btn confirm-modal-btn--${variant}`
    confirmBtn.textContent = confirm

    actions.appendChild(cancelBtn)
    actions.appendChild(confirmBtn)
    modal.appendChild(msg)
    modal.appendChild(actions)
    overlay.appendChild(modal)
    document.body.appendChild(overlay)

    // Focus the cancel button by default (safer)
    cancelBtn.focus()

    activeModal = { el: overlay, resolve }

    const close = (result) => {
      overlay.classList.add("confirm-overlay--closing")
      modal.classList.add("confirm-modal--closing")
      setTimeout(() => {
        overlay.remove()
        activeModal = null
        resolve(result)
      }, 150)
    }

    cancelBtn.addEventListener("click", () => close(false))
    confirmBtn.addEventListener("click", () => close(true))
    overlay.addEventListener("click", (e) => {
      if (e.target === overlay) close(false)
    })
    overlay.addEventListener("keydown", (e) => {
      if (e.key === "Escape") {
        close(false)
        return
      }
      if (e.key === "Tab") {
        const focusable = modal.querySelectorAll("button")
        if (focusable.length === 0) return
        const first = focusable[0]
        const last = focusable[focusable.length - 1]
        if (e.shiftKey && document.activeElement === first) {
          e.preventDefault()
          last.focus()
        } else if (!e.shiftKey && document.activeElement === last) {
          e.preventDefault()
          first.focus()
        }
      }
    })
  })
}
