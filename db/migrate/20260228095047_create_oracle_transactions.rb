class CreateOracleTransactions < ActiveRecord::Migration[8.1]
  def change
    create_table :oracle_transactions do |t|
      t.references :match, null: false, foreign_key: true
      t.references :verification, foreign_key: true
      t.string :action, null: false
      t.string :status, null: false, default: "pending"
      t.json :payload
      t.text :signature
      t.string :tx_hash
      t.string :error_message

      t.timestamps
    end

    add_index :oracle_transactions, :tx_hash
  end
end
