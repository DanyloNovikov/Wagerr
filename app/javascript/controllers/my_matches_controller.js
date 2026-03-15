import { Controller } from "@hotwired/stimulus"

const STATUS_CLASSES = {
  waiting: "status-waiting",
  pending_deposits: "status-pending",
  matched: "status-matched",
  pending_verification: "status-pending",
  verified: "status-verified",
  settled: "status-settled",
  disputed: "status-disputed",
  cancelled: "status-cancelled"
}

export default class extends Controller {
  static targets = ["grid", "loading", "empty", "notConnected", "count", "filterPill"]

  connect() {
    this.currentFilter = ""
    this.allMatches = []
    this.loadMatches()
  }

  async loadMatches() {
    const token = localStorage.getItem("starkzeal_token")
    if (!token) {
      this.loadingTarget.classList.add("hidden")
      this.notConnectedTarget.classList.remove("hidden")
      return
    }

    try {
      const resp = await fetch("/me/matches?per_page=50", {
        headers: { "Authorization": `Bearer ${token}` }
      })

      if (!resp.ok) {
        this.loadingTarget.classList.add("hidden")
        this.notConnectedTarget.classList.remove("hidden")
        return
      }

      const data = await resp.json()
      this.allMatches = data.matches || []
      this.render()
    } catch {
      this.loadingTarget.classList.add("hidden")
      this.emptyTarget.classList.remove("hidden")
    }
  }

  filter(event) {
    this.currentFilter = event.currentTarget.dataset.status || ""

    this.filterPillTargets.forEach(pill => {
      const isActive = (pill.dataset.status || "") === this.currentFilter
      pill.className = isActive ? "filter-pill-active" : "filter-pill-inactive"
    })

    this.render()
  }

  render() {
    this.loadingTarget.classList.add("hidden")

    const filtered = this.currentFilter
      ? this.allMatches.filter(m => m.status === this.currentFilter)
      : this.allMatches

    if (filtered.length === 0) {
      this.gridTarget.innerHTML = ""
      this.emptyTarget.classList.remove("hidden")
    } else {
      this.emptyTarget.classList.add("hidden")
      this.gridTarget.innerHTML = filtered.map(m => this.renderCard(m)).join("")
    }

    this.countTarget.textContent = `(${filtered.length})`
  }

  renderCard(match) {
    const statusCls = STATUS_CLASSES[match.status] || "status-cancelled"
    const statusLabel = match.status.replace(/_/g, " ").replace(/\b\w/g, c => c.toUpperCase())

    const players = (match.players || []).map(p => `
      <div class="flex items-center justify-between">
        <span class="text-sm" style="color:var(--text-secondary)">${this.escape(p.user.display_name)}</span>
        <span class="text-xs font-mono" style="color:var(--text-faint)">${this.escape(p.in_game_name)}</span>
      </div>
    `).join("")

    const waitingSlot = match.status === "waiting" ? `
      <div class="flex items-center justify-between pt-2" style="border-top:1px solid rgba(139,92,246,0.1)">
        <span class="text-xs italic" style="color:var(--text-faint)">Waiting for opponent...</span>
      </div>
    ` : ""

    return `
      <a href="/matches/${match.slug}" class="match-card">
        <div class="flex items-center justify-between mb-3">
          <span class="text-xs font-semibold uppercase tracking-wider" style="color:var(--purple-light)">${this.escape(match.game.name)}</span>
          <span class="text-xs font-medium px-2 py-0.5 rounded-[var(--radius-full)] ${statusCls}">${statusLabel}</span>
        </div>
        <div class="text-xl font-bold mb-3" style="color:var(--text-normal)">${this.escape(match.wager_display)}</div>
        <div class="space-y-2">
          ${players}
          ${waitingSlot}
        </div>
      </a>
    `
  }

  escape(str) {
    if (!str) return ""
    const div = document.createElement("div")
    div.textContent = str
    return div.innerHTML
  }
}
