# frozen_string_literal: true

class Tournaments::MatchFactory
  def initialize(tournament_match:)
    @tournament_match = tournament_match
    @tournament = tournament_match.tournament
  end

  def call
    return @tournament_match.match if @tournament_match.match_id.present?

    p1 = @tournament_match.player1_participant
    p2 = @tournament_match.player2_participant

    match = nil

    ActiveRecord::Base.transaction do
      match = Match.create!(
        game: @tournament.game,
        token: @tournament.token,
        wager_amount_wei: @tournament.entry_fee_wei,
        commission_rate: @tournament.commission_rate,
        private: true,
        invite_code: Match.generate_unique_invite_code,
        metadata: {
          tournament_id: @tournament.id,
          tournament_match_id: @tournament_match.id,
          round: @tournament_match.round_number
        }
      )

      MatchPlayer.create!(
        match: match,
        user: p1.user,
        role: "creator",
        in_game_name: p1.in_game_name
      )

      MatchPlayer.create!(
        match: match,
        user: p2.user,
        role: "challenger",
        in_game_name: p2.in_game_name
      )

      match.join_match! # → pending_deposits

      @tournament_match.update!(match_id: match.id)
    end

    match
  end
end
