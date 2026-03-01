class CreateTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :tokens do |t|
      t.string :code, null: false
      t.string :name, null: false
      t.string :symbol, null: false
      t.integer :decimals, null: false, default: 18
      t.string :contract_address, null: false
      t.string :logo_url
      t.boolean :active, default: true, null: false
      t.string :network, default: "all", null: false
      t.integer :position, default: 0, null: false

      t.timestamps
    end
    add_index :tokens, :code, unique: true
    add_index :tokens, :contract_address, unique: true
    add_index :tokens, [ :active, :network ]
  end
end
