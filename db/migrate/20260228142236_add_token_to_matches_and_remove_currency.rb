class AddTokenToMatchesAndRemoveCurrency < ActiveRecord::Migration[8.1]
  def change
    add_reference :matches, :token, null: true, foreign_key: true
    remove_column :matches, :currency, :string, default: "STRK"
  end
end
