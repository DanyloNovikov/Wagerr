// app/javascript/controllers/match_notification_controller.js
import { Controller } from "@hotwired/stimulus"

// Watches for match status changes delivered via Turbo Stream and
// notifies the player with a sound and (when the tab is hidden) a
// browser notification and flashing page title.
//
// Values:
//   status (String) — the server-rendered status on page load.
//                     Used as the baseline; only changes AFTER load trigger a sound.
//   matchId (Number) — the match ID for notification copy.
//   game (String)   — game name for notification copy.
export default class extends Controller {
  static targets = ["statusBadge"]
  static values = {
    status: String,
    matchId: Number,
    game: String
  }

  connect() {
    // Record the status present when the page first loaded.
    // We only fire notifications for status transitions that happen AFTER
    // the initial render (i.e. real-time Turbo Stream updates).
    this._knownStatus = this.statusValue

    // MutationObserver watches the status badge text. When Turbo Stream
    // replaces the partial the badge text changes — we detect that here.
    this._observer = new MutationObserver(this._onBadgeMutation.bind(this))

    if (this.hasStatusBadgeTarget) {
      this._observer.observe(this.statusBadgeTarget, {
        childList: true,
        characterData: true,
        subtree: true
      })
    }

    // Also observe the whole controller element for Turbo Stream replace —
    // when the whole partial is swapped out the `statusBadge` target may
    // be removed and re-added, so we re-attach on attribute/childList changes.
    this._rootObserver = new MutationObserver(this._onRootMutation.bind(this))
    this._rootObserver.observe(this.element, { childList: true, subtree: false })

    // Stale-data recovery: if the tab was hidden for >30s, reload on return
    // so that any Turbo Stream updates missed during disconnect are recovered.
    this._lastVisible = Date.now()
    this._onVisibility = () => {
      if (!document.hidden) {
        const elapsed = Date.now() - this._lastVisible
        if (elapsed > 30000) {
          Turbo.visit(window.location.href, { action: "replace" })
        }
      } else {
        this._lastVisible = Date.now()
      }
    }
    document.addEventListener("visibilitychange", this._onVisibility)
  }

  disconnect() {
    this._observer?.disconnect()
    this._rootObserver?.disconnect()
    this._clearTitleFlash?.()
    document.removeEventListener("visibilitychange", this._onVisibility)
  }

  // ── Private ──────────────────────────────────────────────────────────────

  _onRootMutation() {
    // After a Turbo Stream replace the target reference may be stale.
    // Re-attach the badge observer if the target is now in the DOM.
    if (this.hasStatusBadgeTarget) {
      this._observer.disconnect()
      this._observer.observe(this.statusBadgeTarget, {
        childList: true,
        characterData: true,
        subtree: true
      })
    }
  }

  _onBadgeMutation() {
    if (!this.hasStatusBadgeTarget) return

    // Normalise the visible text to a status key (e.g. "Pending deposits" → "pending_deposits")
    const raw = this.statusBadgeTarget.textContent.trim()
    const newStatus = raw.toLowerCase().replace(/\s+/g, "_")

    if (!newStatus || newStatus === this._knownStatus) return

    this._knownStatus = newStatus
    this._handleStatusChange(newStatus)
  }

  _handleStatusChange(status) {
    const ALERT_STATUSES = ["verified", "settled", "disputed", "cancelled"]
    if (!ALERT_STATUSES.includes(status)) return

    this._playSound(status)
    this._browserNotification(status)
    if (document.hidden) this._flashTitle(status)
  }

  _playSound(status) {
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)()

      if (status === "disputed" || status === "cancelled") {
        // Lower warning tone — two descending pulses
        this._beep(ctx, 400, 0, 0.10, 0.5)
        this._beep(ctx, 300, 0.3, 0.08, 0.5)
      } else {
        // Cheerful double-beep for verified / settled
        this._beep(ctx, 880, 0, 0.08, 0.2)
        this._beep(ctx, 1100, 0.2, 0.08, 0.2)
      }
    } catch { /* audio not available */ }
  }

  _beep(ctx, frequency, startOffset, volume, duration) {
    const osc = ctx.createOscillator()
    const gain = ctx.createGain()
    osc.connect(gain)
    gain.connect(ctx.destination)
    osc.type = "sine"
    osc.frequency.value = frequency
    gain.gain.value = volume
    osc.start(ctx.currentTime + startOffset)
    gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + startOffset + duration)
    osc.stop(ctx.currentTime + startOffset + duration)
  }

  _browserNotification(status) {
    if (!("Notification" in window)) return

    if (document.hidden && Notification.permission === "granted") {
      const title = this._notifTitle(status)
      const body = this._notifBody(status)
      new Notification(title, {
        body,
        icon: "/icon.png",
        tag: `match_${this.matchIdValue}_${status}`
      })
    } else if (Notification.permission === "default") {
      Notification.requestPermission()
    }
  }

  _notifTitle(status) {
    const labels = {
      settled: "Match Settled",
      verified: "Match Verified",
      disputed: "Match Disputed",
      cancelled: "Match Cancelled"
    }
    return `StarkZeal — ${labels[status] || status}`
  }

  _notifBody(status) {
    const game = this.gameValue || "Match"
    if (status === "settled") return `Your ${game} match has been settled. Check the result!`
    if (status === "verified") return `Your ${game} match result has been verified.`
    if (status === "disputed") return `Your ${game} match has been flagged as disputed. Support has been notified.`
    if (status === "cancelled") return `Your ${game} match was cancelled.`
    return `${game} match status: ${status}`
  }

  _flashTitle(status) {
    const emoji = (status === "settled" || status === "verified") ? "\u2705" : "\u26A0"
    const label = status.charAt(0).toUpperCase() + status.slice(1)
    const original = document.title

    let flashing = true
    const iv = setInterval(() => {
      document.title = flashing ? `${emoji} Match ${label}` : original
      flashing = !flashing
    }, 900)

    const stop = () => {
      clearInterval(iv)
      document.title = original
      document.removeEventListener("visibilitychange", stop)
    }

    this._clearTitleFlash = stop
    document.addEventListener("visibilitychange", stop)
  }
}
