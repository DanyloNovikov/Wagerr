class AddApiTypeToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :api_type, :string
    add_column :games, :api_identifier_label, :string
    add_column :games, :api_identifier_hint, :string
  end
end
