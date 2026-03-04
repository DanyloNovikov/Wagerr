# frozen_string_literal: true

class CreateTournaments < ActiveRecord::Migration[8.1]
  def change
    create_table :tournaments do |t|
      t.string   :title,            null: false
      t.string   :status,           null: false, default: "draft"
      t.string   :prize_pool_model, null: false
      t.integer  :max_participants, null: false
      t.string   :entry_fee_wei,    null: false
      t.string   :prize_pool_wei,   null: false, default: "0"
      t.decimal  :commission_rate,  precision: 4, scale: 2, default: "3.5"
      t.integer  :current_round,    null: false, default: 0
      t.integer  :total_rounds,     null: false
      t.string   :invite_code
      t.boolean  :private,          null: false, default: false
      t.datetime :started_at
      t.datetime :completed_at
      t.references :game,    null: false, foreign_key: true
      t.references :token,   null: false, foreign_key: true
      t.references :creator, null: false, foreign_key: { to_table: :users }
      t.references :winner,              foreign_key: { to_table: :users }
      t.jsonb    :metadata
      t.timestamps null: false
    end

    add_index :tournaments, :status
    add_index :tournaments, [ :game_id, :status ]
    add_index :tournaments, :invite_code, unique: true, where: "invite_code IS NOT NULL"
    add_index :tournaments, [ :status, :created_at ], order: { created_at: :desc },
              name: "index_tournaments_on_open_lobby"

    add_check_constraint :tournaments,
      "max_participants IN (4, 8, 16, 32)",
      name: "chk_tournaments_max_participants_power_of_2"
    add_check_constraint :tournaments,
      "prize_pool_model IN ('per_match', 'pooled')",
      name: "chk_tournaments_prize_pool_model"
    add_check_constraint :tournaments,
      "private = false OR invite_code IS NOT NULL",
      name: "chk_tournaments_private_requires_invite_code"
  end
end
