class CreateUserGameSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :user_game_settings do |t|
      t.references :user, null: false, foreign_key: true
      t.references :game, null: false, foreign_key: true
      t.string :default_in_game_name, null: false

      t.timestamps
    end

    add_index :user_game_settings, [ :user_id, :game_id ], unique: true
  end
end
