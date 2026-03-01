class CreateMatches < ActiveRecord::Migration[8.1]
  def change
    create_table :matches do |t|
      t.references :game, null: false, foreign_key: true
      t.string :status, null: false, default: "waiting"
      t.string :wager_amount_wei, null: false
      t.string :currency, default: "STRK"
      t.decimal :commission_rate, precision: 4, scale: 2, default: 3.5
      t.references :winner, foreign_key: { to_table: :users }
      t.string :contract_match_id
      t.string :chain_tx_hash
      t.datetime :started_at
      t.datetime :completed_at
      t.string :dispute_reason
      t.json :metadata

      t.timestamps
    end

    add_index :matches, :status
    add_index :matches, :contract_match_id
  end
end
