class CreateMatchPlayers < ActiveRecord::Migration[8.1]
  def change
    create_table :match_players do |t|
      t.references :match, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :role, null: false, default: "challenger"
      t.string :in_game_name
      t.string :result
      t.datetime :joined_at

      t.timestamps
    end

    add_index :match_players, [ :match_id, :user_id ], unique: true
  end
end
