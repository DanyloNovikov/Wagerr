(function() {
  "use strict";

  document.addEventListener("DOMContentLoaded", function() {
    var supportLink = null;
    var navLinks = document.querySelectorAll("#header ul.tabs > li > a");
    for (var i = 0; i < navLinks.length; i++) {
      if (navLinks[i].textContent.trim() === "Support") {
        supportLink = navLinks[i];
        break;
      }
    }
    if (!supportLink) return;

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

    // Initial fetch + poll every 10 seconds
    console.log("[SupportNotif] started, supportLink found:", !!supportLink);
    pollCount();
    setInterval(pollCount, 10000);

    function updateBadge(count) {
      count = Math.max(0, count);
      badge.setAttribute("data-count", count);
      badge.textContent = count;
      badge.style.display = count > 0 ? "inline-block" : "none";
    }

    function flashSupport() {
      supportLink.classList.remove("support-flash");
      void supportLink.offsetWidth;
      supportLink.classList.add("support-flash");
    }
  });
})();
