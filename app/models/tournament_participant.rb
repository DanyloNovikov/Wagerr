# frozen_string_literal: true

# == Schema Information
#
# Table name: tournament_participants
#
#  id                  :bigint           not null, primary key
#  tournament_id       :bigint           not null
#  user_id             :bigint           not null
#  in_game_name        :string           not null
#  seed                :integer
#  eliminated_at_round :integer
#  deposit_tx_hash     :string
#  deposited           :boolean          default(FALSE), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#
class TournamentParticipant < ApplicationRecord
  belongs_to :tournament
  belongs_to :user

  validates :in_game_name, presence: true
  validates :user_id, uniqueness: { scope: :tournament_id, message: "already registered for this tournament" }
end
