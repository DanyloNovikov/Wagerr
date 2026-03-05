(function() {
  "use strict";

  document.addEventListener("DOMContentLoaded", function() {
    var badge = document.getElementById("support-notif-badge");
    var bellIcon = document.getElementById("support-bell-icon");
    if (!badge || !bellIcon) return;

    // Fetch initial open ticket count
    fetch("/admin/support_tickets/open_count.json", { credentials: "same-origin" })
      .then(function(r) { return r.json(); })
      .then(function(data) { updateBadge(data.count); })
      .catch(function() {});

    // Connect to ActionCable (uses Warden session cookie, no JWT needed)
    if (typeof ActionCable === "undefined") return;

    var consumer = ActionCable.createConsumer("/cable");
    consumer.subscriptions.create("SupportAdminChannel", {
      received: function(data) {
        if (data.type === "new_ticket") {
          incrementBadge();
          flashBell();
        } else if (data.type === "new_message") {
          flashBell();
        } else if (data.type === "ticket_resolved" || data.type === "ticket_closed") {
          decrementBadge();
        }
      }
    });

    function updateBadge(count) {
      count = Math.max(0, parseInt(count) || 0);
      badge.setAttribute("data-count", count);
      badge.textContent = count;
      badge.style.display = count > 0 ? "inline-block" : "none";
    }

    function incrementBadge() {
      var count = (parseInt(badge.getAttribute("data-count")) || 0) + 1;
      updateBadge(count);
    }

    function decrementBadge() {
      var count = (parseInt(badge.getAttribute("data-count")) || 0) - 1;
      updateBadge(count);
    }

    function flashBell() {
      bellIcon.classList.remove("support-bell-flash");
      // Force reflow to restart animation
      void bellIcon.offsetWidth;
      bellIcon.classList.add("support-bell-flash");
    }
  });
})();
