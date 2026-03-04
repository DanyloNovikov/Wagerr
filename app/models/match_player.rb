# frozen_string_literal: true

# == Schema Information
#
# Table name: match_players
#
#  id              :bigint           not null, primary key
#  deposit_tx_hash :string
#  deposited       :boolean          default(FALSE), not null
#  in_game_name    :string
#  joined_at       :datetime
#  profile_data    :jsonb            default({}), not null
#  result          :string
#  role            :string           default("challenger"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  match_id        :integer          not null
#  user_id         :integer          not null
#
class MatchPlayer < ApplicationRecord
  belongs_to :match
  belongs_to :user

  validates :role, presence: true, inclusion: { in: %w[creator challenger] }
  validates :result, inclusion: { in: %w[win loss draw] }, allow_nil: true
  validates :user_id, uniqueness: { scope: :match_id, message: "already joined this match" }
  validates :in_game_name, presence: true

  before_validation :set_joined_at

  private

  def set_joined_at
    self.joined_at ||= Time.current
  end
end
