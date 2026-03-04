# frozen_string_literal: true

class Tournaments::Canceller
  def initialize(tournament:, user:)
    @tournament = tournament
    @user = user
  end

  def call
    unless @user.admin? || @tournament.creator == @user
      raise ::BaseValidator::ValidationError.new({ general: "Only the creator can cancel this tournament" })
    end

    unless @tournament.draft? || @tournament.registration? || @tournament.locked?
      raise ::BaseValidator::ValidationError.new({ general: "Cannot cancel a tournament that is already in progress" })
    end

    @tournament.cancel!
    @tournament.broadcast_lobby_remove

    @tournament
  end
end
