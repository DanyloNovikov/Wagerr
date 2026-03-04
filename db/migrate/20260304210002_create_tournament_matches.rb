# frozen_string_literal: true

class CreateTournamentMatches < ActiveRecord::Migration[8.1]
  def change
    create_table :tournament_matches do |t|
      t.references :tournament, null: false, foreign_key: true
      t.references :match, foreign_key: true
      t.integer    :round_number, null: false
      t.integer    :slot_number,  null: false
      t.references :player1_participant, foreign_key: { to_table: :tournament_participants }
      t.references :player2_participant, foreign_key: { to_table: :tournament_participants }
      t.references :winner_participant,  foreign_key: { to_table: :tournament_participants }
      t.boolean    :bye, null: false, default: false
      t.bigint     :next_match_id
      t.timestamps null: false
    end

    add_index :tournament_matches, [ :tournament_id, :round_number, :slot_number ], unique: true,
              name: "idx_tournament_matches_on_tid_round_slot"
    add_index :tournament_matches, [ :tournament_id, :round_number ]
    add_index :tournament_matches, :next_match_id, where: "next_match_id IS NOT NULL"

    add_foreign_key :tournament_matches, :tournament_matches, column: :next_match_id
  end
end
