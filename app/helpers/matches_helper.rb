# frozen_string_literal: true

module MatchesHelper
  STATUS_CLASSES = {
    "waiting" => "status-waiting",
    "pending_deposits" => "status-pending",
    "matched" => "status-matched",
    "pending_verification" => "status-pending",
    "verified" => "status-verified",
    "settled" => "status-settled",
    "disputed" => "status-disputed",
    "cancelled" => "status-cancelled"
  }.freeze

  def match_status_class(status)
    STATUS_CLASSES[status.to_s] || "status-cancelled"
  end
end
