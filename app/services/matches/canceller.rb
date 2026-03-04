# frozen_string_literal: true

class Matches::Canceller
  def initialize(user:, match:)
    @user = user
    @match = match
  end

  MAX_CONSECUTIVE_CANCELS = 3

  def call
    raise ::BaseValidator::ValidationError.new({ general: "Only the creator can cancel" }) unless @match.creator == @user
    raise ::BaseValidator::ValidationError.new({ general: "Cannot cancel a match in progress" }) if @match.matched? || @match.pending_verification? || @match.verified?
    raise ::BaseValidator::ValidationError.new({ general: "You have cancelled #{MAX_CONSECUTIVE_CANCELS} matches in a row. Please complete a match before creating a new one." }) if consecutive_cancel_limit_reached?

    was_waiting = @match.waiting?
    @match.cancel!

    @match.broadcast_lobby_remove if was_waiting

    if @match.match_players.where(deposited: true).exists?
      OracleRefundJob.perform_later(@match.id)
    end

    broadcast_update
    @match
  end

  private

  def consecutive_cancel_limit_reached?
    recent = @user.matches
      .joins(:match_players).where(match_players: { role: "creator" })
      .where.not(id: @match.id)
      .order(created_at: :desc)
      .limit(MAX_CONSECUTIVE_CANCELS)
      .pluck(:status)

    recent.size == MAX_CONSECUTIVE_CANCELS && recent.all? { |s| s == "cancelled" }
  end

  def broadcast_update
    @match.broadcast_replace_to(
      "match_#{@match.id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: @match.reload }
    )
  end
end
