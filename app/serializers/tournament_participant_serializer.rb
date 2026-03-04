# frozen_string_literal: true

class TournamentParticipantSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      user: {
        id: @record.user.id,
        display_name: @record.user.display_name
      },
      in_game_name: @record.in_game_name,
      seed: @record.seed,
      eliminated_at_round: @record.eliminated_at_round
    }
  end
end
