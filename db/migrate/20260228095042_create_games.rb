class CreateGames < ActiveRecord::Migration[8.1]
  def change
    create_table :games do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.boolean :active, default: true
      t.integer :min_players, default: 2
      t.integer :max_players, default: 2
      t.text :verification_prompt

      t.timestamps
    end

    add_index :games, :name, unique: true
    add_index :games, :slug, unique: true
  end
end
