(function() {
  "use strict";

  document.addEventListener("DOMContentLoaded", function() {
    // ── Support bell (existing) ──────────────────────────────────────────────
    var supportLink = null;
    var navLinks = document.querySelectorAll("#header ul.tabs > li > a");
    for (var i = 0; i < navLinks.length; i++) {
      if (navLinks[i].textContent.trim() === "Support") {
        supportLink = navLinks[i];
        break;
      }
    }

    if (supportLink) {
      var badge = document.createElement("span");
      badge.id = "support-notif-badge";
      badge.setAttribute("data-count", "0");
      badge.textContent = "0";
      badge.style.display = "none";
      supportLink.appendChild(badge);
      supportLink.style.position = "relative";

      var lastCount = -1;

      function pollCount() {
        fetch("/admin/support_tickets/open_count.json", { credentials: "same-origin" })
          .then(function(r) { return r.json(); })
          .then(function(data) {
            var count = parseInt(data.count) || 0;
            if (lastCount >= 0 && count > lastCount) flashSupport();
            lastCount = count;
            updateBadge(count);
          })
          .catch(function() {});
      }

      pollCount();
      setInterval(pollCount, 10000);

      function updateBadge(count) {
        count = Math.max(0, count);
        badge.setAttribute("data-count", count);
        badge.textContent = count;
        badge.style.display = count > 0 ? "inline-block" : "none";
      }

      function flashSupport() {
        supportLink.classList.remove("support-bell-flash");
        void supportLink.offsetWidth;
        supportLink.classList.add("support-bell-flash");
      }
    }

    // ── Disputed match notifications via WebSocket ──────────────────────────
    // The admin pipeline is Sprockets-only, so we cannot import @rails/actioncable
    // as an ESM module. Instead we speak the ActionCable wire protocol directly
    // over a plain WebSocket, which has no external dependencies.
    //
    // Resolve the cable endpoint from the <meta name="action-cable-url"> tag
    // that Rails' action_cable_meta_tag helper inserts, falling back to /cable.
    var cableMeta = document.querySelector("meta[name='action-cable-url']");
    var cableEndpoint = cableMeta ? cableMeta.getAttribute("content") : "/cable";

    // Use a plain WebSocket to talk to ActionCable's wire protocol. This avoids
    // any dependency on the @rails/actioncable npm package inside Sprockets.
    var ws = null;
    var wsReconnectTimer = null;
    var DISPUTED_ALERT_CONTAINER_ID = "admin-disputed-alert-container";

    function ensureAlertContainer() {
      var existing = document.getElementById(DISPUTED_ALERT_CONTAINER_ID);
      if (existing) return existing;

      var container = document.createElement("div");
      container.id = DISPUTED_ALERT_CONTAINER_ID;
      container.style.cssText = [
        "position: fixed",
        "top: 60px",
        "right: 16px",
        "z-index: 9999",
        "display: flex",
        "flex-direction: column",
        "gap: 8px",
        "max-width: 380px",
        "pointer-events: none"
      ].join(";");
      document.body.appendChild(container);
      return container;
    }

    function showDisputedAlert(data) {
      var container = ensureAlertContainer();

      var alert = document.createElement("div");
      alert.style.cssText = [
        "background: #1e0f0f",
        "border: 1px solid #ef4444",
        "border-left: 4px solid #ef4444",
        "border-radius: 8px",
        "padding: 12px 16px",
        "box-shadow: 0 4px 24px rgba(239,68,68,0.25)",
        "pointer-events: auto",
        "cursor: pointer",
        "animation: slideInRight 0.3s ease"
      ].join(";");

      var title = document.createElement("div");
      title.style.cssText = "font-weight: 700; font-size: 13px; color: #ef4444; margin-bottom: 4px;";
      title.textContent = "\u26A0\uFE0F Disputed Match";

      var body = document.createElement("div");
      body.style.cssText = "font-size: 12px; color: #f5f5f5; line-height: 1.5;";

      var game = escape(data.game || "Unknown");
      var wager = escape(data.wager || "");
      var players = Array.isArray(data.players) ? data.players.map(escape).join(" vs ") : "";
      var reason = escape(data.reason || "");

      body.innerHTML = [
        "<strong>" + game + "</strong>",
        wager ? " \u00B7 " + wager : "",
        players ? "<br>" + players : "",
        reason ? "<br><em>" + reason + "</em>" : ""
      ].join("");

      var matchUrl = "/admin/matches/" + parseInt(data.match_id, 10);
      alert.appendChild(title);
      alert.appendChild(body);

      alert.addEventListener("click", function() {
        window.location.href = matchUrl;
      });

      container.appendChild(alert);

      // Auto-dismiss after 15 seconds
      setTimeout(function() {
        alert.style.opacity = "0";
        alert.style.transition = "opacity 0.4s";
        setTimeout(function() {
          if (alert.parentNode) alert.parentNode.removeChild(alert);
        }, 400);
      }, 15000);
    }

    function playDisputedSound() {
      try {
        var ctx = new (window.AudioContext || window.webkitAudioContext)();

        // Lower warning tone (440 Hz) — distinct from support reply (660 Hz)
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.type = "sine";
        osc.frequency.value = 440;
        gain.gain.value = 0.12;
        osc.start();
        gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.5);
        osc.stop(ctx.currentTime + 0.5);

        // Second descending pulse for urgency
        var osc2 = ctx.createOscillator();
        var gain2 = ctx.createGain();
        osc2.connect(gain2);
        gain2.connect(ctx.destination);
        osc2.type = "sine";
        osc2.frequency.value = 330;
        gain2.gain.value = 0.10;
        osc2.start(ctx.currentTime + 0.25);
        gain2.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + 0.7);
        osc2.stop(ctx.currentTime + 0.7);
      } catch (e) { /* audio not available */ }
    }

    function flashDisputedTitle(matchId) {
      var original = document.title;
      var flashing = true;
      var iv = setInterval(function() {
        document.title = flashing ? "\u26A0 DISPUTED #" + matchId : original;
        flashing = !flashing;
      }, 900);
      // Stop flashing when the tab gains focus
      var stop = function() {
        clearInterval(iv);
        document.title = original;
        document.removeEventListener("visibilitychange", stop);
      };
      document.addEventListener("visibilitychange", stop);
    }

    function handleDisputedMatch(data) {
      playDisputedSound();
      showDisputedAlert(data);
      if (document.hidden) flashDisputedTitle(data.match_id);
    }

    function connectWebSocket() {
      // Build the ActionCable handshake URL
      var wsUrl = cableEndpoint.replace(/^http/, "ws");
      ws = new WebSocket(wsUrl);

      ws.onopen = function() {
        // Subscribe to the support_admin channel
        ws.send(JSON.stringify({
          command: "subscribe",
          identifier: JSON.stringify({ channel: "SupportAdminChannel" })
        }));
      };

      ws.onmessage = function(event) {
        var msg;
        try { msg = JSON.parse(event.data); } catch (e) { return; }

        // ActionCable sends a welcome ping and subscription confirmation first
        if (!msg.message) return;

        var data = msg.message;
        if (!data || !data.type) return;

        if (data.type === "disputed_match") {
          handleDisputedMatch(data);
        }
        // new_message and ticket_resolved are handled by the admin support panel —
        // no additional handling needed here for those types.
      };

      ws.onclose = function() {
        // Reconnect after 5 seconds on unexpected close
        wsReconnectTimer = setTimeout(connectWebSocket, 5000);
      };

      ws.onerror = function() {
        ws.close();
      };
    }

    // Inject the slideInRight keyframe once
    var style = document.createElement("style");
    style.textContent = "@keyframes slideInRight { from { transform: translateX(110%); opacity: 0; } to { transform: translateX(0); opacity: 1; } }";
    document.head.appendChild(style);

    connectWebSocket();
  });

  // Tiny XSS-safe escape helper for content inserted via innerHTML
  function escape(str) {
    var d = document.createElement("div");
    d.textContent = String(str);
    return d.innerHTML;
  }
})();
