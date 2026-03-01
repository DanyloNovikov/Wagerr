# frozen_string_literal: true

class Matches::Canceller
  def initialize(user:, match:)
    @user = user
    @match = match
  end

  def call
    raise "Only the creator can cancel" unless @match.creator == @user
    raise "Cannot cancel a match in progress" if @match.matched? || @match.pending_verification? || @match.verified?

    was_waiting = @match.waiting?
    @match.cancel!

    @match.broadcast_lobby_remove if was_waiting

    if @match.match_players.where(deposited: true).exists?
      OracleRefundJob.perform_later(@match.id)
    end

    @match
  end
end
