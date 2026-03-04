# frozen_string_literal: true

class TournamentAdvancementJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 10.seconds, attempts: 5

  def perform(match_id)
    match = Match.find(match_id)
    return unless match.settled? || match.verified?
    return unless match.winner

    tm_id = match.metadata&.dig("tournament_match_id")
    return unless tm_id

    tournament_match = TournamentMatch.includes(:tournament).find(tm_id)
    return if tournament_match.winner_participant_id.present?

    winner_participant = tournament_match.tournament.tournament_participants
                           .find_by!(user: match.winner)

    Tournaments::AdvancementEngine.new(
      tournament_match: tournament_match,
      winner_participant: winner_participant
    ).call
  end
end
