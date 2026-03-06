class AddResolutionNotesToMatches < ActiveRecord::Migration[8.1]
  def change
    add_column :matches, :resolution_notes, :text
  end
end
