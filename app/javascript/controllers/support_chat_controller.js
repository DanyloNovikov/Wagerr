import { Controller } from "@hotwired/stimulus"
import { confirmModal } from "helpers/confirm_modal"

export default class extends Controller {
  static targets = [
    "newTicketForm", "chatWindow", "messages", "input", "inputArea",
    "subject", "body", "error", "submitBtn", "charCount",
    "ticketSubject", "ticketStatus", "closeBtn", "reopenBtn"
  ]

  connect() {
    this._refreshToken()
    if (this._token) this._loadTicket()

    // Re-check token when auth-gate reveals this element
    this._observer = new MutationObserver(() => {
      if (!this._token && !this.element.classList.contains("hidden")) {
        this._refreshToken()
        if (this._token) this._loadTicket()
      }
    })
    this._observer.observe(this.element.parentElement, { attributes: true, subtree: true, attributeFilter: ["class"] })
  }

  disconnect() {
    this._channel?.unsubscribe?.()
    this._consumer?.disconnect?.()
    this._observer?.disconnect?.()
  }

  _refreshToken() {
    this._token = localStorage.getItem("starkzeal_token")
  }

  async _loadTicket() {
    this._refreshToken()
    try {
      const resp = await fetch("/support/ticket", {
        headers: { Authorization: `Bearer ${this._token}` }
      })
      const data = await resp.json()
      const ticket = data.ticket || (data.id ? data : null)

      if (ticket && (ticket.status === "open" || ticket.status === "in_progress")) {
        this._ticket = ticket
        this._showChat(ticket)
        this._subscribeToChannel(ticket.id)
      } else {
        this._showNewTicketForm()
      }
    } catch {
      this._showNewTicketForm()
    }
  }

  async createTicket(e) {
    e.preventDefault()
    const subject = this.subjectTarget.value.trim()
    const body = this.bodyTarget.value.trim()

    if (!subject || subject.length < 5) return this._showError("Subject must be at least 5 characters")
    if (!body) return this._showError("Please describe your issue")

    this.submitBtnTarget.disabled = true
    this._refreshToken()
    try {
      const resp = await fetch("/support/ticket", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${this._token}`
        },
        body: JSON.stringify({ subject, body })
      })
      const data = await resp.json()
      if (resp.ok) {
        this._ticket = data
        this._showChat(data)
        this._subscribeToChannel(data.id)
      } else {
        const msg = data.errors?.base || data.errors?.subject || data.errors?.initial_body || data.error || "Failed to open ticket"
        this._showError(Array.isArray(msg) ? msg[0] : msg)
      }
    } catch {
      this._showError("Network error. Please try again.")
    }
    this.submitBtnTarget.disabled = false
  }

  sendMessage() {
    const body = this.inputTarget.value.trim()
    if (!body || !this._channel) return

    this._channel.perform("send_message", { body })
    this.inputTarget.value = ""
    this._updateCharCount()
  }

  handleKeydown(e) {
    if (e.key === "Enter" && (e.ctrlKey || e.metaKey)) {
      e.preventDefault()
      this.sendMessage()
    }
    this._updateCharCount()
  }

  async closeTicket() {
    if (!await confirmModal("Close this support ticket?", { confirm: "Close Ticket", variant: "danger" })) return
    await this._updateStatus("close")
  }

  async reopenTicket() {
    await this._updateStatus("reopen")
  }

  async _updateStatus(action) {
    try {
      const resp = await fetch(`/support/ticket/${action}`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${this._token}`
        }
      })
      const data = await resp.json()
      if (resp.ok) this._updateStatusUI(data.status)
    } catch { /* silently fail */ }
  }

  _showChat(ticket) {
    this.newTicketFormTarget.classList.add("hidden")
    this.chatWindowTarget.classList.remove("hidden")
    this.ticketSubjectTarget.textContent = ticket.subject
    this._updateStatusUI(ticket.status)

    // Render existing messages
    if (ticket.messages) {
      this.messagesTarget.innerHTML = ""
      ticket.messages.forEach(msg => this._appendMessage(msg))
    }
  }

  _showNewTicketForm() {
    this.newTicketFormTarget.classList.remove("hidden")
    this.chatWindowTarget.classList.add("hidden")
  }

  _updateStatusUI(status) {
    this.ticketStatusTarget.textContent = status.replace("_", " ")
    const accepting = status === "open" || status === "in_progress"
    this.inputAreaTarget.classList.toggle("hidden", !accepting)
    this.closeBtnTarget.classList.toggle("hidden", !accepting)
    if (this.hasReopenBtnTarget) this.reopenBtnTarget.classList.toggle("hidden", accepting)
  }

  _subscribeToChannel(ticketId) {
    // Dynamic import to avoid loading ActionCable on every page
    import("@rails/actioncable").then(({ createConsumer }) => {
      // Pass JWT as URL query param — Connection#connect reads request.params[:token]
      this._consumer = createConsumer(`/cable?token=${encodeURIComponent(this._token)}`)
      this._channel = this._consumer.subscriptions.create(
        { channel: "SupportTicketChannel" },
        {
          received: (data) => {
            if (data.error) {
              this._showError(data.error)
            } else if (data.type === "status_change") {
              this._updateStatusUI(data.status)
            } else {
              this._appendMessage(data)
              if (data.from_admin) this._notifyReply(data)
            }
          }
        }
      )
    })
  }

  _appendMessage(msg) {
    const el = document.createElement("div")
    el.className = `support-msg ${msg.from_admin ? "support-msg-admin" : "support-msg-user"}`
    el.id = `support_message_${msg.id}`

    // Build DOM nodes explicitly — never use innerHTML with user-controlled data.
    const header = document.createElement("div")
    header.className = "support-msg-header"

    const sender = document.createElement("strong")
    sender.textContent = msg.sender || ""

    const time = document.createElement("span")
    time.className = "support-msg-time"
    time.textContent = new Date(msg.created_at).toLocaleTimeString()

    header.appendChild(sender)
    header.appendChild(time)

    const body = document.createElement("p")
    body.className = "support-msg-body"
    body.textContent = msg.body

    el.appendChild(header)
    el.appendChild(body)

    this.messagesTarget.appendChild(el)
    this.messagesTarget.scrollTop = this.messagesTarget.scrollHeight
  }

  _showError(msg) {
    this.errorTarget.textContent = msg
    this.errorTarget.classList.remove("hidden")
    setTimeout(() => this.errorTarget.classList.add("hidden"), 5000)
  }

  _updateCharCount() {
    if (!this.hasCharCountTarget || !this.hasInputTarget) return
    this.charCountTarget.textContent = `${this.inputTarget.value.length} / 4000`
  }

  _notifyReply(msg) {
    // Browser notification if page is not focused
    if (document.hidden && Notification.permission === "granted") {
      new Notification("StarkZeal Support", {
        body: msg.body.length > 100 ? msg.body.slice(0, 100) + "..." : msg.body,
        icon: "/icon.png",
        tag: `support_msg_${msg.id}`
      })
    } else if (Notification.permission === "default") {
      Notification.requestPermission()
    }

    // Play a subtle sound
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)()
      const osc = ctx.createOscillator()
      const gain = ctx.createGain()
      osc.connect(gain)
      gain.connect(ctx.destination)
      osc.frequency.value = 660
      gain.gain.value = 0.08
      osc.start()
      gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.3)
      osc.stop(ctx.currentTime + 0.3)
    } catch { /* audio not available */ }

    // Flash page title
    if (document.hidden) {
      const original = document.title
      let flashing = true
      const iv = setInterval(() => {
        document.title = flashing ? "New reply — Support" : original
        flashing = !flashing
      }, 1000)
      const stop = () => { clearInterval(iv); document.title = original; document.removeEventListener("visibilitychange", stop) }
      document.addEventListener("visibilitychange", stop)
    }
  }
}
