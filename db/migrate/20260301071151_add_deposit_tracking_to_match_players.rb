class AddDepositTrackingToMatchPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :match_players, :deposited, :boolean, default: false, null: false
    add_column :match_players, :deposit_tx_hash, :string

    remove_column :matches, :expires_at, :datetime if column_exists?(:matches, :expires_at)
  end
end
