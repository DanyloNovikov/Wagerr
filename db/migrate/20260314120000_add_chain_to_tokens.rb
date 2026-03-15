# frozen_string_literal: true

class AddChainToTokens < ActiveRecord::Migration[8.1]
  def up
    # Step 1: Add chain_id nullable first so we can backfill
    add_column :tokens, :chain_id, :bigint
    add_column :tokens, :coingecko_id, :string

    # Step 2: Backfill chain_id using the sepolia chain (the only active chain in MVP)
    execute <<~SQL
      UPDATE tokens
      SET chain_id = (
        SELECT id FROM chains WHERE network = 'sepolia' LIMIT 1
      )
      WHERE chain_id IS NULL
    SQL

    # Step 3: Add NOT NULL constraint now that all rows have a value
    change_column_null :tokens, :chain_id, false

    # Step 4: Foreign key constraint
    add_foreign_key :tokens, :chains, on_delete: :cascade

    # Step 5: Drop old indexes
    remove_index :tokens, :code, if_exists: true
    remove_index :tokens, :contract_address, if_exists: true
    remove_index :tokens, %i[active network], if_exists: true

    # Step 6: Add new composite indexes
    add_index :tokens, %i[chain_id code], unique: true
    add_index :tokens, %i[chain_id contract_address], unique: true
    add_index :tokens, %i[chain_id active]

    # Step 7: Drop the network column
    remove_column :tokens, :network
  end

  def down
    add_column :tokens, :network, :string, null: false, default: "all"

    remove_index :tokens, %i[chain_id active], if_exists: true
    remove_index :tokens, %i[chain_id contract_address], if_exists: true
    remove_index :tokens, %i[chain_id code], if_exists: true

    add_index :tokens, :code, unique: true
    add_index :tokens, :contract_address, unique: true
    add_index :tokens, %i[active network]

    remove_foreign_key :tokens, :chains
    remove_column :tokens, :coingecko_id
    remove_column :tokens, :chain_id
  end
end
