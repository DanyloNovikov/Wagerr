# frozen_string_literal: true

# db/migrate/20260304190000_add_private_matches.rb
class AddPrivateMatches < ActiveRecord::Migration[8.1]
  def change
    add_column :matches, :private, :boolean, default: false, null: false
    add_column :matches, :invite_code, :string
    add_index :matches, :invite_code, unique: true, where: "invite_code IS NOT NULL"
  end
end
