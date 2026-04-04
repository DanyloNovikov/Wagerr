# frozen_string_literal: true

class LockTournamentJob < ApplicationJob
  queue_as :default
  retry_on StandardError, wait: 5.seconds, attempts: 3

  def perform(tournament_id)
    tournament = Tournament.lock.find(tournament_id)
    return unless tournament.registration?
    return unless tournament.full?

    tournament.lock_bracket!
    tournament.broadcast_lobby_remove

    Tournaments::BracketGenerator.new(tournament).call

    # Create Match records for all round-1 non-bye slots
    tournament.tournament_matches
      .where(round_number: 1, bye: false)
      .find_each do |tm|
        next unless tm.both_players_ready?

        Tournaments::MatchFactory.new(tournament_match: tm).call
      end

    tournament.update!(current_round: 1)
    tournament.start!
    tournament.broadcast_bracket_update
  end
end
