# frozen_string_literal: true

class AddSlugToMatchesAndTournaments < ActiveRecord::Migration[8.1]
  def change
    add_column :matches, :slug, :string
    add_index  :matches, :slug, unique: true, where: "slug IS NOT NULL"

    add_column :tournaments, :slug, :string
    add_index  :tournaments, :slug, unique: true, where: "slug IS NOT NULL"
  end
end
