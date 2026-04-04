import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["connected", "disconnected", "address", "avatarLetter"]

  connect() {
    this.token = localStorage.getItem("wagerr_token")
    this.walletAddress = localStorage.getItem("wagerr_address")

    if (this.token && this.walletAddress) {
      this.showConnected()
    }

    this._onRequestConnect = () => this.connectWallet()
    window.addEventListener("wallet:request-connect", this._onRequestConnect)
  }

  disconnect() {
    window.removeEventListener("wallet:request-connect", this._onRequestConnect)
    if (this._starknet?.off) {
      this._starknet.off("accountsChanged", this._onAccountChanged)
      this._starknet.off("networkChanged", this._onNetworkChanged)
    }
  }

  // Detect wallet across different injection patterns
  detectWallet() {
    return window.starknet_braavos || window.starknet_argentX || window.starknet
  }

  async connectWallet() {
    if (this.connecting) return
    this.connecting = true
    this.disableConnectButtons()

    try {
      const starknet = this.detectWallet()
      if (!starknet) {
        const isMobile = /iPhone|iPad|iPod|Android/i.test(navigator.userAgent)
        if (isMobile) {
          alert("Please open this page in your Braavos or Argent mobile wallet browser.")
        } else {
          alert("Please install the ArgentX or Braavos wallet extension for your browser.")
        }
        return
      }

      console.log("[Wagerr] Enabling wallet…", starknet.id || starknet.name)
      const enabled = await starknet.enable()

      // Address can live in different places depending on wallet & version
      const address =
        starknet.selectedAddress ||
        starknet.account?.address ||
        enabled?.selectedAddress ||
        enabled?.account?.address
      if (!address) {
        console.error("[Wagerr] No address after enable", { starknet, enabled })
        alert("Could not read wallet address. Please unlock your wallet and try again.")
        return
      }

      console.log("[Wagerr] Wallet address:", address)

      // Step 1: get nonce from backend
      const nonceResp = await fetch("/auth/nonce", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ starknet_address: address })
      })
      if (!nonceResp.ok) {
        const err = await nonceResp.text()
        console.error("[Wagerr] Nonce request failed:", nonceResp.status, err)
        alert("Server error while preparing sign-in. Check console for details.")
        return
      }
      const nonceData = await nonceResp.json()
      console.log("[Wagerr] Nonce received:", nonceData.nonce_message)

      // Step 2: ask wallet to sign typed data
      const typedData = {
        types: {
          StarkNetDomain: [
            { name: "name", type: "felt" },
            { name: "version", type: "felt" },
            { name: "chainId", type: "felt" }
          ],
          Message: [
            { name: "nonce", type: "felt" }
          ]
        },
        primaryType: "Message",
        domain: {
          name: "Wagerr",
          version: "1",
          chainId: document.querySelector('meta[name="starknet-chain-id"]')?.content || "SN_SEPOLIA"
        },
        message: {
          nonce: nonceData.nonce_message
        }
      }

      const account = starknet.account || enabled?.account
      if (!account) {
        console.error("[Wagerr] No account object found", { starknet, enabled })
        alert("Wallet connected but no account found. Try refreshing the page.")
        return
      }

      console.log("[Wagerr] Requesting signature…")
      const signature = await account.signMessage(typedData)
      console.log("[Wagerr] Signature received:", signature)

      // Compute the typed data hash the wallet signed. account.hashMessage() is part
      // of the starknet.js Account interface (v5+) and available on ArgentX and Braavos.
      // The backend needs this hash to call is_valid_signature on the account contract
      // without reimplementing SNIP-12 Pedersen hashing in Ruby.
      let messageHash = null
      if (typeof account.hashMessage === "function") {
        messageHash = await account.hashMessage(typedData)
      }
      console.log("[Wagerr] Message hash:", messageHash)

      if (!messageHash) {
        console.error("[Wagerr] account.hashMessage not available", account)
        alert("Your wallet extension does not support hashMessage. Please update ArgentX or Braavos to the latest version.")
        return
      }

      // Normalize signature to array of strings
      let sigArray
      if (Array.isArray(signature)) {
        sigArray = signature.map(String)
      } else if (signature && typeof signature === "object") {
        sigArray = [signature.r, signature.s].filter(Boolean).map(String)
      } else {
        sigArray = [String(signature)]
      }

      // Step 3: verify signature on backend — send hash alongside signature so the
      // backend can call is_valid_signature on the account contract.
      const verifyResp = await fetch("/auth/verify", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          starknet_address: address,
          signature: sigArray,
          message_hash: messageHash
        })
      })
      if (!verifyResp.ok) {
        const err = await verifyResp.text()
        console.error("[Wagerr] Verify failed:", verifyResp.status, err)
        alert("Signature verification failed. Check console for details.")
        return
      }
      const verifyData = await verifyResp.json()

      if (verifyData.token) {
        localStorage.setItem("wagerr_token", verifyData.token)
        localStorage.setItem("wagerr_address", address)
        if (verifyData.user?.id) localStorage.setItem("wagerr_user_id", String(verifyData.user.id))
        this.token = verifyData.token
        this.walletAddress = address

        // Store wallet reference and attach account/network change listeners
        this._starknet = starknet
        this._onAccountChanged = () => this.disconnectWallet()
        this._onNetworkChanged = () => this.disconnectWallet()
        if (starknet.on) {
          starknet.on("accountsChanged", this._onAccountChanged)
          starknet.on("networkChanged", this._onNetworkChanged)
        }

        this.enableConnectButtons()
        this.showConnected()
        this.connecting = false
        console.log("[Wagerr] Connected successfully!")
        return
      } else {
        console.error("[Wagerr] No token in verify response:", verifyData)
        alert(verifyData.error || "Authentication failed. Please try again.")
      }
    } catch (error) {
      console.error("[Wagerr] Wallet connection failed:", error)
      if (error.message?.includes("User abort") || error.message?.includes("rejected")) {
        console.log("[Wagerr] User cancelled signing")
      } else {
        alert(`Wallet connection failed: ${error.message || "Unknown error"}`)
      }
    } finally {
      this.connecting = false
      this.enableConnectButtons()
    }
  }

  disableConnectButtons() {
    document.querySelectorAll("[data-action*='connectWallet']").forEach(btn => {
      btn.disabled = true
      btn.classList.add("opacity-50", "cursor-not-allowed", "pointer-events-none")
    })
  }

  enableConnectButtons() {
    document.querySelectorAll("[data-action*='connectWallet']").forEach(btn => {
      btn.disabled = false
      btn.classList.remove("opacity-50", "cursor-not-allowed", "pointer-events-none")
    })
  }

  disconnectWallet() {
    localStorage.removeItem("wagerr_token")
    localStorage.removeItem("wagerr_address")
    localStorage.removeItem("wagerr_user_id")
    localStorage.removeItem("wagerr_nickname")
    this.token = null
    this.walletAddress = null
    fetch("/auth/logout", { method: "DELETE" }).finally(() => {
      this.showDisconnected()
      window.location.reload()
    })
  }

  showConnected() {
    this.disconnectedTarget.classList.add("hidden")
    this.connectedTarget.classList.remove("hidden")
    this.connectedTarget.style.display = "flex"
    if (this.hasAddressTarget) {
      const addr = this.walletAddress
      this.addressTarget.textContent = `${addr.slice(0, 6)}...${addr.slice(-4)}`
    }
    if (this.hasAvatarLetterTarget) {
      const nickname = localStorage.getItem("wagerr_nickname")
      const addr = this.walletAddress
      this.avatarLetterTarget.textContent = this.getInitials(nickname || addr)
    }
    // Dispatch event for other controllers
    window.dispatchEvent(new CustomEvent("wallet:connected"))
  }

  showDisconnected() {
    this.connectedTarget.classList.add("hidden")
    this.connectedTarget.style.display = ""
    this.disconnectedTarget.classList.remove("hidden")
    // Dispatch event for other controllers
    window.dispatchEvent(new CustomEvent("wallet:disconnected"))
  }

  getInitials(name) {
    if (!name) return "?"
    const words = name.trim().split(/\s+/)
    if (words.length >= 2) {
      return (words[0][0] + words[1][0]).toUpperCase()
    }
    return name.slice(0, 2).toUpperCase()
  }

  static getAuthHeaders() {
    const token = localStorage.getItem("wagerr_token")
    return token ? { "Authorization": `Bearer ${token}` } : {}
  }
}
