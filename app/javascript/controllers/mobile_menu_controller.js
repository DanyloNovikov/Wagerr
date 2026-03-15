// app/javascript/controllers/mobile_menu_controller.js
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["drawer", "hamburger", "closeIcon", "openIcon"]
  static values = { open: { type: Boolean, default: false } }

  connect() {
    this._onKeydown = (e) => { if (e.key === "Escape") this.close() }
    this._onOutsideClick = (e) => {
      if (this.openValue && !this.element.contains(e.target)) this.close()
    }
    window.addEventListener("keydown", this._onKeydown)
    document.addEventListener("click", this._onOutsideClick, true)
  }

  disconnect() {
    window.removeEventListener("keydown", this._onKeydown)
    document.removeEventListener("click", this._onOutsideClick, true)
  }

  toggle() {
    this.openValue ? this.close() : this.open()
  }

  open() {
    this.openValue = true
    this.drawerTarget.classList.remove("mobile-menu--hidden")
    this.drawerTarget.classList.add("mobile-menu--visible")
    this.drawerTarget.setAttribute("aria-hidden", "false")
    this.hamburgerTarget.setAttribute("aria-expanded", "true")
    this.openIconTarget.classList.add("hidden")
    this.closeIconTarget.classList.remove("hidden")
    document.body.style.overflow = "hidden"
  }

  close() {
    this.openValue = false
    this.drawerTarget.classList.remove("mobile-menu--visible")
    this.drawerTarget.classList.add("mobile-menu--hidden")
    this.drawerTarget.setAttribute("aria-hidden", "true")
    this.hamburgerTarget.setAttribute("aria-expanded", "false")
    this.closeIconTarget.classList.add("hidden")
    this.openIconTarget.classList.remove("hidden")
    document.body.style.overflow = ""
  }

  // Called via data-action on each nav link inside the drawer
  closeOnNavigate() {
    this.close()
  }
}
