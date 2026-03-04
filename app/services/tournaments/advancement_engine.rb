# frozen_string_literal: true

class Tournaments::AdvancementEngine
  def initialize(tournament_match:, winner_participant:, skip_broadcast: false)
    @tournament_match = tournament_match
    @winner_participant = winner_participant
    @tournament = tournament_match.tournament
    @skip_broadcast = skip_broadcast
  end

  def call
    # Validate winner is actually a player in this match
    valid_ids = [
      @tournament_match.player1_participant_id,
      @tournament_match.player2_participant_id
    ].compact

    unless valid_ids.include?(@winner_participant.id)
      raise ArgumentError,
        "winner_participant #{@winner_participant.id} is not a player in tournament_match #{@tournament_match.id}"
    end

    # Idempotency guard
    return if @tournament_match.winner_participant_id.present?

    @tournament_match.with_lock do
      return if @tournament_match.winner_participant_id.present?

      @tournament_match.update!(winner_participant_id: @winner_participant.id)

      # Mark loser as eliminated
      loser = find_loser
      loser&.update!(eliminated_at_round: @tournament_match.round_number)

      if @tournament_match.final?
        complete_tournament!
      else
        advance_winner!
      end
    end

    @tournament.broadcast_bracket_update unless @skip_broadcast
  end

  private

  def find_loser
    loser_id = [ @tournament_match.player1_participant_id, @tournament_match.player2_participant_id ]
      .compact
      .find { |id| id != @winner_participant.id }

    TournamentParticipant.find_by(id: loser_id) if loser_id
  end

  def advance_winner!
    next_match = @tournament_match.next_match
    return unless next_match

    next_match.fill_player_slot!(@winner_participant)

    if next_match.both_players_ready?
      Tournaments::MatchFactory.new(tournament_match: next_match).call
    end

    # Check if round is complete
    current_round = @tournament_match.round_number
    round_complete = @tournament.tournament_matches
      .where(round_number: current_round, bye: false, winner_participant_id: nil)
      .none?

    if round_complete
      @tournament.update!(current_round: current_round)
    end
  end

  def complete_tournament!
    @tournament.update!(winner: @winner_participant.user)
    @tournament.complete!

    Trust::ScoreCalculator.new(user: @winner_participant.user, event: :clean_match).call
  end
end
