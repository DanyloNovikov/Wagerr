# frozen_string_literal: true

class AddProfileDataToMatchPlayers < ActiveRecord::Migration[8.0]
  def change
    add_column :match_players, :profile_data, :jsonb, default: {}, null: false
  end
end
