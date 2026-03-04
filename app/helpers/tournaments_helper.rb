# frozen_string_literal: true

module TournamentsHelper
  TOURNAMENT_STATUS_CLASSES = {
    "draft"        => "status-cancelled",
    "registration" => "status-waiting",
    "locked"       => "status-pending",
    "in_progress"  => "status-matched",
    "completed"    => "status-settled",
    "cancelled"    => "status-cancelled"
  }.freeze

  def tournament_status_class(status)
    TOURNAMENT_STATUS_CLASSES[status.to_s] || "status-cancelled"
  end

  # Returns bottom margin (px) for bracket match slots so later rounds are
  # vertically centred relative to their predecessors.
  # Round 1 = no gap (8px base), each subsequent round doubles the gap.
  def round_slot_gap(total_rounds, round)
    base = 12
    gap = base * (2**(round - 1))
    "#{gap}px"
  end
end
