# frozen_string_literal: true

class GameApi::BaseVerifier
  class VerificationError < StandardError; end

  # Return status constants
  STATUS_WINNER_FOUND = "winner_found"
  STATUS_DRAW = "draw"
  STATUS_NOT_FOUND = "not_found"
  STATUS_ERROR = "error"

  def initialize(match)
    @match = match
    @player1 = match.creator_mp
    @player2 = match.challenger_mp
  end

  # Must return a hash:
  # {
  #   status: STATUS_WINNER_FOUND | STATUS_DRAW | STATUS_NOT_FOUND | STATUS_ERROR,
  #   winner_name: "username" (only if status == winner_found),
  #   loser_name: "username" (only if status == winner_found),
  #   details: { ... game-specific data ... },
  #   raw_response: "JSON string of raw API response",
  #   source: "chess_com_api" | "supercell_api"
  # }
  def verify
    raise NotImplementedError, "Subclasses must implement #verify"
  end

  private

  def match_started_at
    @match.started_at || @match.created_at
  end
end
