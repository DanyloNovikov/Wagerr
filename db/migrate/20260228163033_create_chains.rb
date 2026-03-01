class CreateChains < ActiveRecord::Migration[8.1]
  def change
    create_table :chains do |t|
      t.string  :name,                    null: false
      t.string  :network,                 null: false
      t.string  :chain_id,                null: false
      t.string  :rpc_url,                 null: false
      t.string  :escrow_contract_address
      t.string  :oracle_wallet_address
      t.string  :explorer_url
      t.boolean :active,                  null: false, default: false

      t.timestamps
    end

    add_index :chains, :network, unique: true
    add_index :chains, :active
  end
end
