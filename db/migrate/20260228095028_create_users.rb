class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :starknet_address, null: false
      t.string :nickname
      t.string :nonce, null: false
      t.decimal :trust_score, precision: 5, scale: 2, null: false, default: 100.0
      t.integer :matches_won, default: 0
      t.integer :matches_lost, default: 0
      t.integer :matches_drawn, default: 0
      t.string :total_wagered_wei, default: "0"
      t.string :total_won_wei, default: "0"
      t.boolean :banned, default: false
      t.string :ban_reason

      t.timestamps
    end

    add_index :users, :starknet_address, unique: true
  end
end
