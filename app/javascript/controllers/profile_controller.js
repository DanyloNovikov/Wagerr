import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "nickname", "nicknameDisplay", "nicknameEdit", "nicknameInput",
    "address", "avatarLetter", "avatarFallback", "avatarImg", "avatarUpload",
    "trustScore", "trustRing",
    "wins", "losses", "draws",
    "totalMatches", "winRate", "matchCount",
    "matchHistory", "gameStats", "copyBtn", "memberBadge",
    "gameDefaults", "gameDefaultInput", "gameDefaultSaved"
  ]

  connect() {
    this.loadProfile()
  }

  async loadProfile() {
    const token = localStorage.getItem("starkzeal_token")
    if (!token) return

    try {
      const resp = await fetch("/me", {
        headers: { "Authorization": `Bearer ${token}` }
      })

      if (!resp.ok) return

      const data = await resp.json()
      const user = data.user

      // Avatar
      if (user.avatar_url) {
        this.avatarImgTarget.src = user.avatar_url
        this.avatarImgTarget.classList.remove("hidden")
        this.avatarFallbackTarget.classList.add("hidden")
      } else if (this.hasAvatarLetterTarget) {
        this.avatarLetterTarget.textContent = this.getInitials(user.nickname || user.display_name)
      }

      // Store nickname for navbar avatar
      localStorage.setItem("starkzeal_nickname", user.nickname || user.display_name || "")

      // Name + address
      this.nicknameTarget.textContent = user.nickname || user.display_name
      this.addressTarget.textContent = user.starknet_address

      // Show copy button
      if (this.hasCopyBtnTarget) {
        this.copyBtnTarget.classList.remove("hidden")
      }

      // Trust score + animated ring
      const trust = parseFloat(user.trust_score) || 0
      this.trustScoreTarget.textContent = trust.toFixed(0)
      if (this.hasTrustRingTarget) {
        const circumference = 2 * Math.PI * 35
        const offset = circumference - (trust / 100) * circumference
        requestAnimationFrame(() => {
          this.trustRingTarget.style.strokeDashoffset = offset
        })
      }

      // Stats
      const wins = user.matches_won || 0
      const losses = user.matches_lost || 0
      const draws = user.matches_drawn || 0
      const total = wins + losses + draws

      this.winsTarget.textContent = wins
      this.lossesTarget.textContent = losses
      this.drawsTarget.textContent = draws

      if (this.hasTotalMatchesTarget) {
        this.totalMatchesTarget.textContent = total
      }
      if (this.hasWinRateTarget) {
        this.winRateTarget.textContent = total > 0 ? `${Math.round((wins / total) * 100)}%` : "--"
      }

      // Member badge
      if (this.hasMemberBadgeTarget) {
        if (total >= 50) {
          this.memberBadgeTarget.textContent = "Veteran"
          this.memberBadgeTarget.style.background = "var(--purple-muted)"
          this.memberBadgeTarget.style.color = "var(--purple-light)"
        } else if (total >= 10) {
          this.memberBadgeTarget.textContent = "Regular"
          this.memberBadgeTarget.style.background = "var(--blue-muted)"
          this.memberBadgeTarget.style.color = "var(--blue)"
        } else {
          this.memberBadgeTarget.textContent = "New Player"
        }
      }

      this.loadGameDefaults(user.game_defaults || {})
      this.loadGameStats(token)
      this.loadMatchHistory(token)
    } catch (error) {
      console.error("Failed to load profile:", error)
    }
  }

  // ── Avatar Upload ──

  triggerUpload() {
    this.avatarUploadTarget.click()
  }

  async uploadAvatar() {
    const file = this.avatarUploadTarget.files[0]
    if (!file) return

    const token = localStorage.getItem("starkzeal_token")
    if (!token) return

    const formData = new FormData()
    formData.append("avatar", file)

    try {
      // Show instant preview
      const previewUrl = URL.createObjectURL(file)
      this.avatarImgTarget.src = previewUrl
      this.avatarImgTarget.classList.remove("hidden")
      this.avatarFallbackTarget.classList.add("hidden")

      const resp = await fetch("/me", {
        method: "PATCH",
        headers: { "Authorization": `Bearer ${token}` },
        body: formData
      })

      if (!resp.ok) {
        // Revert on failure
        const errData = await resp.json().catch(() => ({}))
        console.error("Avatar upload failed:", errData)
        this.avatarImgTarget.classList.add("hidden")
        this.avatarFallbackTarget.classList.remove("hidden")
        return
      }

      const data = await resp.json()
      if (data.user.avatar_url) {
        this.avatarImgTarget.src = data.user.avatar_url
      }
    } catch (error) {
      console.error("Avatar upload failed:", error)
      this.avatarImgTarget.classList.add("hidden")
      this.avatarFallbackTarget.classList.remove("hidden")
    }
  }

  // ── Game Stats ──

  async loadGameStats(token) {
    try {
      const resp = await fetch("/me/game-stats", {
        headers: { "Authorization": `Bearer ${token}` }
      })

      if (!resp.ok) return

      const data = await resp.json()

      if (!data.game_stats || data.game_stats.length === 0) return

      this.gameStatsTarget.innerHTML = data.game_stats.map(g => {
        const barWidth = g.total > 0 ? g.win_rate : 0
        const barColor = barWidth >= 60 ? "var(--green)" : barWidth >= 40 ? "var(--yellow)" : "var(--red)"
        return `
          <div class="flex items-center gap-4 py-3" style="border-bottom:1px solid rgba(139,92,246,0.06)">
            <div class="w-9 h-9 rounded-lg flex items-center justify-center text-sm flex-shrink-0" style="background:var(--purple-muted);color:var(--purple-light)">
              &#127918;
            </div>
            <div class="flex-1 min-w-0">
              <div class="flex items-center justify-between mb-1">
                <span class="text-sm font-semibold" style="color:var(--text-normal)">${this.escape(g.game_name)}</span>
                <span class="text-xs font-medium" style="color:var(--text-faint)">${g.total} match${g.total === 1 ? "" : "es"}</span>
              </div>
              <div class="flex items-center gap-3">
                <div class="flex items-center gap-2 text-xs font-medium">
                  <span style="color:var(--green)">${g.wins}W</span>
                  <span style="color:var(--red)">${g.losses}L</span>
                  <span style="color:var(--purple-light)">${g.draws}D</span>
                </div>
                <div class="flex-1 h-1.5 rounded-full" style="background:var(--bg-darkest)">
                  <div class="h-1.5 rounded-full transition-all duration-500" style="width:${barWidth}%;background:${barColor}"></div>
                </div>
                <span class="text-xs font-bold w-10 text-right" style="color:${barColor}">${g.win_rate}%</span>
              </div>
            </div>
          </div>
        `
      }).join("")
    } catch (error) {
      console.error("Failed to load game stats:", error)
    }
  }

  // ── Match History ──

  async loadMatchHistory(token) {
    try {
      const resp = await fetch("/me/matches", {
        headers: { "Authorization": `Bearer ${token}` }
      })

      if (!resp.ok) return

      const data = await resp.json()

      if (this.hasMatchCountTarget) {
        this.matchCountTarget.textContent = `${data.matches.length} match${data.matches.length === 1 ? "" : "es"}`
      }

      if (data.matches.length === 0) return

      this.matchHistoryTarget.innerHTML = data.matches.map(match => `
        <a href="/matches/${match.id}" class="match-card flex items-center justify-between gap-4 mb-2">
          <div class="flex items-center gap-3">
            <div class="w-9 h-9 rounded-lg flex items-center justify-center text-sm" style="background:var(--purple-muted);color:var(--purple-light)">
              &#127918;
            </div>
            <div>
              <div class="text-sm font-semibold" style="color:var(--text-normal)">${this.escape(match.game?.name || "Match")}</div>
              <div class="text-xs" style="color:var(--text-faint)">${this.escape(match.wager_display || "--")}</div>
            </div>
          </div>
          <div class="flex items-center gap-3">
            <span class="text-xs font-medium px-2 py-1 rounded-full status-${this.escape(match.status)}">${this.escape(match.status)}</span>
          </div>
        </a>
      `).join("")
    } catch (error) {
      console.error("Failed to load match history:", error)
    }
  }

  // ── Nickname Edit ──

  editNickname() {
    this.nicknameInputTarget.value = this.nicknameTarget.textContent
    this.nicknameDisplayTarget.classList.add("hidden")
    this.nicknameEditTarget.classList.remove("hidden")
    this.nicknameInputTarget.focus()
    this.nicknameInputTarget.select()
  }

  cancelNickname() {
    this.nicknameEditTarget.classList.add("hidden")
    this.nicknameDisplayTarget.classList.remove("hidden")
  }

  nicknameKeydown(event) {
    if (event.key === "Enter") {
      event.preventDefault()
      this.saveNickname()
    } else if (event.key === "Escape") {
      this.cancelNickname()
    }
  }

  async saveNickname() {
    const newName = this.nicknameInputTarget.value.trim()
    if (newName.length < 2 || newName.length > 30) return

    const token = localStorage.getItem("starkzeal_token")
    if (!token) return

    try {
      const resp = await fetch("/me", {
        method: "PATCH",
        headers: {
          "Authorization": `Bearer ${token}`,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({ nickname: newName })
      })

      if (!resp.ok) {
        console.error("Failed to update nickname:", await resp.text())
        return
      }

      const data = await resp.json()
      this.nicknameTarget.textContent = data.user.nickname || data.user.display_name
      this.cancelNickname()
    } catch (error) {
      console.error("Failed to save nickname:", error)
    }
  }

  // ── Game Defaults ──

  loadGameDefaults(defaults) {
    localStorage.setItem("starkzeal_game_defaults", JSON.stringify(defaults))

    this.gameDefaultInputTargets.forEach(input => {
      const slug = input.dataset.gameSlug
      if (defaults[slug]) {
        input.value = defaults[slug]
      }
      input.addEventListener("input", () => this.debounceSaveGameDefault(input))
    })
  }

  debounceSaveGameDefault(input) {
    const slug = input.dataset.gameSlug
    clearTimeout(this[`_saveTimer_${slug}`])
    this[`_saveTimer_${slug}`] = setTimeout(() => this.saveGameDefault(input), 600)
  }

  async saveGameDefault(input) {
    const slug = input.dataset.gameSlug
    const value = input.value.trim()
    const token = localStorage.getItem("starkzeal_token")
    if (!token) return

    try {
      const resp = await fetch("/me", {
        method: "PATCH",
        headers: {
          "Authorization": `Bearer ${token}`,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({ game_defaults: { [slug]: value } })
      })

      if (!resp.ok) return

      const data = await resp.json()
      localStorage.setItem("starkzeal_game_defaults", JSON.stringify(data.user.game_defaults || {}))

      // Flash checkmark
      const saved = this.gameDefaultSavedTargets.find(el => el.dataset.gameSlug === slug)
      if (saved) {
        saved.style.opacity = "1"
        setTimeout(() => { saved.style.opacity = "0" }, 1500)
      }
    } catch (error) {
      console.error("Failed to save game default:", error)
    }
  }

  // ── Escape ──

  escape(str) {
    if (!str) return ""
    const div = document.createElement("div")
    div.textContent = str
    return div.innerHTML
  }

  // ── Initials ──

  getInitials(name) {
    if (!name) return "?"
    const words = name.trim().split(/\s+/)
    if (words.length >= 2) {
      return (words[0][0] + words[1][0]).toUpperCase()
    }
    return name.slice(0, 2).toUpperCase()
  }

  // ── Copy Address ──

  copyAddress() {
    const addr = this.addressTarget.textContent
    if (!addr || addr.includes("Connect")) return
    navigator.clipboard.writeText(addr).then(() => {
      const btn = this.copyBtnTarget
      btn.innerHTML = `<svg class="w-3.5 h-3.5" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24" stroke-width="2" stroke="var(--green)"><path stroke-linecap="round" stroke-linejoin="round" d="M4.5 12.75l6 6 9-13.5"/></svg>`
      setTimeout(() => {
        btn.innerHTML = `<svg class="w-3.5 h-3.5" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24" stroke-width="2" stroke="var(--text-faint)"><path stroke-linecap="round" stroke-linejoin="round" d="M15.75 17.25v3.375c0 .621-.504 1.125-1.125 1.125h-9.5a1.125 1.125 0 01-1.125-1.125V7.875c0-.621.504-1.125 1.125-1.125H6.75a9.06 9.06 0 011.5.124m7.5 10.376h3.375c.621 0 1.125-.504 1.125-1.125V11.25c0-4.46-3.243-8.161-7.5-8.876a9.06 9.06 0 00-1.5-.124H9.375c-.621 0-1.125.504-1.125 1.125v3.5m7.5 10.375H9.375a1.125 1.125 0 01-1.125-1.125v-9.25m12 6.625v-1.875a3.375 3.375 0 00-3.375-3.375h-1.5a1.125 1.125 0 01-1.125-1.125v-1.5a3.375 3.375 0 00-3.375-3.375H9.75"/></svg>`
      }, 1500)
    })
  }
}
