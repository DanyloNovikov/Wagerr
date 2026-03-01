# frozen_string_literal: true

# == Schema Information
#
# Table name: user_game_settings
#
#  id                   :bigint           not null, primary key
#  default_in_game_name :string           not null
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  game_id              :bigint           not null
#  user_id              :bigint           not null
#
class UserGameSetting < ApplicationRecord
  belongs_to :user
  belongs_to :game

  validates :default_in_game_name, presence: true
  validates :game_id, uniqueness: { scope: :user_id }
end
