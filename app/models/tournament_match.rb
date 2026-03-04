# frozen_string_literal: true

# == Schema Information
#
# Table name: tournament_matches
#
#  id                      :bigint           not null, primary key
#  tournament_id           :bigint           not null
#  match_id                :bigint
#  round_number            :integer          not null
#  slot_number             :integer          not null
#  player1_participant_id  :bigint
#  player2_participant_id  :bigint
#  winner_participant_id   :bigint
#  bye                     :boolean          default(FALSE), not null
#  next_match_id           :bigint
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#
class TournamentMatch < ApplicationRecord
  belongs_to :tournament
  belongs_to :match, optional: true
  belongs_to :player1_participant, class_name: "TournamentParticipant", optional: true
  belongs_to :player2_participant, class_name: "TournamentParticipant", optional: true
  belongs_to :winner_participant, class_name: "TournamentParticipant", optional: true
  belongs_to :next_match, class_name: "TournamentMatch", optional: true

  has_many :previous_matches, class_name: "TournamentMatch", foreign_key: :next_match_id, inverse_of: :next_match

  def both_players_ready?
    player1_participant_id.present? && player2_participant_id.present?
  end

  def final?
    next_match_id.nil?
  end

  def fill_player_slot!(participant)
    if player1_participant_id.nil?
      update!(player1_participant_id: participant.id)
    elsif player2_participant_id.nil?
      update!(player2_participant_id: participant.id)
    else
      raise "Both player slots already filled for TournamentMatch ##{id}"
    end
  end
end
