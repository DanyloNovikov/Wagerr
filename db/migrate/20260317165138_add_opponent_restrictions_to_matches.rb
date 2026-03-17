class AddOpponentRestrictionsToMatches < ActiveRecord::Migration[8.1]
  def change
    add_column :matches, :opponent_restrictions, :jsonb
  end
end
