import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["icon", "label"]
  static values = { text: String, masked: String }

  connect() {
    if (this.hasMaskedValue && this.hasLabelTarget) {
      this.revealed = false
    }
  }

  toggleReveal(e) {
    e.stopPropagation()
    if (!this.hasLabelTarget) return
    this.revealed = !this.revealed
    this.labelTarget.textContent = this.revealed ? this.textValue : this.maskedValue
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.textValue)
    } catch {
      const ta = document.createElement("textarea")
      ta.value = this.textValue
      ta.style.cssText = "position:fixed;opacity:0"
      document.body.appendChild(ta)
      ta.select()
      document.execCommand("copy")
      document.body.removeChild(ta)
    }
    this.showCopied()
  }

  showCopied() {
    if (!this.hasIconTarget) return

    this.iconTarget.style.color = "var(--green)"
    this.iconTarget.innerHTML = '<path stroke-linecap="round" stroke-linejoin="round" d="M4.5 12.75l6 6 9-13.5"/>'
    this.element.style.background = "rgba(35,165,90,0.1)"

    setTimeout(() => {
      this.iconTarget.style.color = ""
      this.iconTarget.innerHTML = '<path stroke-linecap="round" stroke-linejoin="round" d="M15.666 3.888A2.25 2.25 0 0 0 13.5 2.25h-3c-1.03 0-1.9.693-2.166 1.638m7.332 0c.055.194.084.4.084.612v0a.75.75 0 0 1-.75.75H9.75a.75.75 0 0 1-.75-.75v0c0-.212.03-.418.084-.612m7.332 0c.646.049 1.288.11 1.927.184 1.1.128 1.907 1.077 1.907 2.185V19.5a2.25 2.25 0 0 1-2.25 2.25H6.75A2.25 2.25 0 0 1 4.5 19.5V6.257c0-1.108.806-2.057 1.907-2.185a48.208 48.208 0 0 1 1.927-.184"/>'
      this.element.style.background = ""
    }, 1500)
  }
}
