# frozen_string_literal: true

class TournamentMatchSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      round_number: @record.round_number,
      slot_number: @record.slot_number,
      player1: serialize_participant(@record.player1_participant),
      player2: serialize_participant(@record.player2_participant),
      winner: serialize_participant(@record.winner_participant),
      bye: @record.bye?,
      match_id: @record.match_id,
      match_status: @record.match&.status,
      next_match_id: @record.next_match_id
    }
  end

  private

  def serialize_participant(participant)
    return nil unless participant

    {
      id: participant.id,
      in_game_name: participant.in_game_name,
      user: {
        id: participant.user.id,
        display_name: participant.user.display_name
      }
    }
  end
end
