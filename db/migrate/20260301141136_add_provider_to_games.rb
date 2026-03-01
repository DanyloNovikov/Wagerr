class AddProviderToGames < ActiveRecord::Migration[8.1]
  def change
    add_reference :games, :provider, foreign_key: true
  end
end
