# frozen_string_literal: true

class CreateTournamentParticipants < ActiveRecord::Migration[8.1]
  def change
    create_table :tournament_participants do |t|
      t.references :tournament, null: false, foreign_key: true
      t.references :user,       null: false, foreign_key: true
      t.string     :in_game_name, null: false
      t.integer    :seed
      t.integer    :eliminated_at_round
      t.string     :deposit_tx_hash
      t.boolean    :deposited, null: false, default: false
      t.timestamps null: false
    end

    add_index :tournament_participants, [ :tournament_id, :user_id ], unique: true
    add_index :tournament_participants, [ :tournament_id, :seed ]
  end
end
