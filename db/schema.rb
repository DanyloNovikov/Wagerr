# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_03_17_165138) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_admin_comments", force: :cascade do |t|
    t.bigint "author_id"
    t.string "author_type"
    t.text "body"
    t.datetime "created_at", null: false
    t.string "namespace"
    t.bigint "resource_id"
    t.string "resource_type"
    t.datetime "updated_at", null: false
    t.index ["author_type", "author_id"], name: "index_active_admin_comments_on_author"
    t.index ["namespace"], name: "index_active_admin_comments_on_namespace"
    t.index ["resource_type", "resource_id"], name: "index_active_admin_comments_on_resource"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "admin_users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.integer "failed_attempts", default: 0, null: false
    t.datetime "locked_at"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.string "role", default: "support", null: false
    t.string "unlock_token"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_admin_users_on_reset_password_token", unique: true
    t.index ["role"], name: "index_admin_users_on_role"
    t.index ["unlock_token"], name: "index_admin_users_on_unlock_token", unique: true
  end

  create_table "chains", force: :cascade do |t|
    t.boolean "active", default: false, null: false
    t.string "chain_id", null: false
    t.datetime "created_at", null: false
    t.string "escrow_contract_address"
    t.string "explorer_url"
    t.string "name", null: false
    t.string "network", null: false
    t.string "oracle_wallet_address"
    t.string "rpc_url", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_chains_on_active"
    t.index ["active"], name: "index_chains_on_active_true", unique: true, where: "(active = true)"
    t.index ["network"], name: "index_chains_on_network", unique: true
  end

  create_table "feature_flags", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "description"
    t.boolean "enabled", default: true, null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_feature_flags_on_key", unique: true
  end

  create_table "games", force: :cascade do |t|
    t.boolean "active", default: true
    t.string "api_identifier_hint"
    t.string "api_identifier_label"
    t.string "api_type"
    t.datetime "created_at", null: false
    t.integer "max_players", default: 2
    t.integer "min_players", default: 2
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.bigint "provider_id"
    t.text "rules"
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.text "verification_prompt"
    t.index ["name"], name: "index_games_on_name", unique: true
    t.index ["provider_id"], name: "index_games_on_provider_id"
    t.index ["slug"], name: "index_games_on_slug", unique: true
  end

  create_table "match_players", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "deposit_tx_hash"
    t.boolean "deposited", default: false, null: false
    t.string "in_game_name"
    t.datetime "joined_at"
    t.bigint "match_id", null: false
    t.jsonb "profile_data", default: {}, null: false
    t.string "result"
    t.string "role", default: "challenger", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["match_id", "user_id"], name: "index_match_players_on_match_id_and_user_id", unique: true
    t.index ["match_id"], name: "index_match_players_on_match_id"
    t.index ["role", "deposited", "match_id"], name: "index_match_players_on_role_deposited_match_id"
    t.index ["user_id"], name: "index_match_players_on_user_id"
  end

  create_table "matches", force: :cascade do |t|
    t.string "chain_tx_hash"
    t.decimal "commission_rate", precision: 4, scale: 2, default: "3.5"
    t.datetime "completed_at"
    t.string "contract_match_id"
    t.datetime "created_at", null: false
    t.string "dispute_reason"
    t.bigint "game_id", null: false
    t.string "invite_code"
    t.jsonb "metadata"
    t.jsonb "opponent_restrictions"
    t.boolean "private", default: false, null: false
    t.text "resolution_notes"
    t.string "slug"
    t.datetime "started_at"
    t.string "status", default: "waiting", null: false
    t.bigint "token_id", null: false
    t.datetime "updated_at", null: false
    t.string "wager_amount_wei", null: false
    t.bigint "winner_id"
    t.index ["contract_match_id"], name: "index_matches_on_contract_match_id"
    t.index ["created_at"], name: "index_matches_on_open_lobby_created_at", order: :desc, where: "(((status)::text = 'waiting'::text) AND (private = false))"
    t.index ["game_id"], name: "index_matches_on_game_id"
    t.index ["invite_code"], name: "index_matches_on_invite_code", unique: true, where: "(invite_code IS NOT NULL)"
    t.index ["slug"], name: "index_matches_on_slug", unique: true, where: "(slug IS NOT NULL)"
    t.index ["status", "created_at"], name: "index_matches_on_status_and_created_at_desc", order: { created_at: :desc }
    t.index ["status", "updated_at"], name: "index_matches_on_status_and_updated_at"
    t.index ["status"], name: "index_matches_on_status"
    t.index ["token_id"], name: "index_matches_on_token_id"
    t.index ["winner_id"], name: "index_matches_on_winner_id"
    t.check_constraint "invite_code IS NULL OR length(invite_code::text) = 8 AND invite_code::text ~ '^[A-Z0-9]{8}$'::text", name: "chk_matches_invite_code_format"
    t.check_constraint "private = false OR invite_code IS NOT NULL", name: "chk_matches_private_requires_invite_code"
  end

  create_table "oracle_transactions", force: :cascade do |t|
    t.string "action", null: false
    t.datetime "created_at", null: false
    t.string "error_message"
    t.bigint "match_id", null: false
    t.jsonb "payload"
    t.text "signature"
    t.string "status", default: "pending", null: false
    t.string "tx_hash"
    t.datetime "updated_at", null: false
    t.bigint "verification_id"
    t.index ["match_id", "action"], name: "index_oracle_transactions_on_match_action_active", unique: true, where: "((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('confirmed'::character varying)::text]))"
    t.index ["match_id"], name: "index_oracle_transactions_on_match_id"
    t.index ["status", "action"], name: "index_oracle_transactions_on_status_and_action"
    t.index ["tx_hash"], name: "index_oracle_transactions_on_tx_hash"
    t.index ["verification_id"], name: "index_oracle_transactions_on_verification_id"
  end

  create_table "providers", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "api_key"
    t.string "base_url", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "provider_type", null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_providers_on_slug", unique: true
  end

  create_table "screenshots", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "match_id", null: false
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["match_id"], name: "index_screenshots_on_match_id"
    t.index ["status"], name: "index_screenshots_on_status"
    t.index ["user_id"], name: "index_screenshots_on_user_id"
  end

  create_table "support_messages", force: :cascade do |t|
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.bigint "sender_id", null: false
    t.string "sender_type", null: false
    t.bigint "support_ticket_id", null: false
    t.index ["sender_type", "sender_id"], name: "index_support_messages_on_sender_type_and_sender_id"
    t.index ["support_ticket_id", "created_at"], name: "index_support_messages_on_support_ticket_id_and_created_at"
    t.index ["support_ticket_id"], name: "index_support_messages_on_support_ticket_id"
    t.check_constraint "length(TRIM(BOTH FROM body)) > 0", name: "chk_support_messages_body_not_blank"
    t.check_constraint "sender_type::text = ANY (ARRAY['User'::character varying::text, 'AdminUser'::character varying::text])", name: "chk_support_messages_sender_type"
  end

  create_table "support_tickets", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "match_id"
    t.string "status", default: "open", null: false
    t.string "subject", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["match_id"], name: "index_support_tickets_on_match_id"
    t.index ["status"], name: "index_support_tickets_on_status"
    t.index ["user_id"], name: "index_support_tickets_on_user_id"
    t.index ["user_id"], name: "index_support_tickets_one_active_per_user", unique: true, where: "((status)::text = ANY (ARRAY[('open'::character varying)::text, ('in_progress'::character varying)::text]))"
    t.check_constraint "status::text = ANY (ARRAY['open'::character varying::text, 'in_progress'::character varying::text, 'resolved'::character varying::text, 'closed'::character varying::text])", name: "chk_support_tickets_status"
  end

  create_table "tokens", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.bigint "chain_id", null: false
    t.string "code", null: false
    t.string "coingecko_id"
    t.string "contract_address", null: false
    t.datetime "created_at", null: false
    t.integer "decimals", default: 18, null: false
    t.string "logo_url"
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.string "symbol", null: false
    t.datetime "updated_at", null: false
    t.index ["chain_id", "active"], name: "index_tokens_on_chain_id_and_active"
    t.index ["chain_id", "code"], name: "index_tokens_on_chain_id_and_code", unique: true
    t.index ["chain_id", "contract_address"], name: "index_tokens_on_chain_id_and_contract_address", unique: true
  end

  create_table "tournament_matches", force: :cascade do |t|
    t.boolean "bye", default: false, null: false
    t.datetime "created_at", null: false
    t.bigint "match_id"
    t.bigint "next_match_id"
    t.bigint "player1_participant_id"
    t.bigint "player2_participant_id"
    t.integer "round_number", null: false
    t.integer "slot_number", null: false
    t.bigint "tournament_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "winner_participant_id"
    t.index ["match_id"], name: "index_tournament_matches_on_match_id"
    t.index ["next_match_id"], name: "index_tournament_matches_on_next_match_id", where: "(next_match_id IS NOT NULL)"
    t.index ["player1_participant_id"], name: "index_tournament_matches_on_player1_participant_id"
    t.index ["player2_participant_id"], name: "index_tournament_matches_on_player2_participant_id"
    t.index ["tournament_id", "round_number", "slot_number"], name: "idx_tournament_matches_on_tid_round_slot", unique: true
    t.index ["tournament_id", "round_number", "winner_participant_id"], name: "index_tournament_matches_on_round_completion_check", where: "(bye = false)"
    t.index ["tournament_id", "round_number"], name: "index_tournament_matches_on_tournament_id_and_round_number"
    t.index ["tournament_id"], name: "index_tournament_matches_on_tournament_id"
    t.index ["winner_participant_id"], name: "index_tournament_matches_on_winner_participant_id", where: "(winner_participant_id IS NOT NULL)"
    t.check_constraint "round_number > 0", name: "chk_tournament_matches_round_number_positive"
    t.check_constraint "slot_number > 0", name: "chk_tournament_matches_slot_number_positive"
    t.check_constraint "winner_participant_id IS NULL OR bye = true OR winner_participant_id = player1_participant_id OR winner_participant_id = player2_participant_id", name: "chk_tournament_matches_winner_is_a_player"
  end

  create_table "tournament_participants", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "deposit_tx_hash"
    t.boolean "deposited", default: false, null: false
    t.integer "eliminated_at_round"
    t.string "in_game_name", null: false
    t.integer "seed"
    t.bigint "tournament_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["eliminated_at_round"], name: "index_tournament_participants_on_eliminated_at_round", where: "(eliminated_at_round IS NOT NULL)"
    t.index ["tournament_id", "id"], name: "index_tournament_participants_on_undeposited", where: "(deposited = false)"
    t.index ["tournament_id", "seed"], name: "index_tournament_participants_on_tournament_id_and_seed"
    t.index ["tournament_id", "user_id"], name: "index_tournament_participants_on_tournament_id_and_user_id", unique: true
    t.index ["tournament_id"], name: "index_tournament_participants_on_tournament_id"
    t.index ["user_id"], name: "index_tournament_participants_on_user_id"
    t.check_constraint "eliminated_at_round IS NULL OR eliminated_at_round > 0", name: "chk_tournament_participants_eliminated_at_round_positive"
  end

  create_table "tournaments", force: :cascade do |t|
    t.decimal "commission_rate", precision: 4, scale: 2, default: "3.5", null: false
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.bigint "creator_id", null: false
    t.integer "current_round", default: 0, null: false
    t.string "entry_fee_wei", null: false
    t.bigint "game_id", null: false
    t.string "invite_code"
    t.integer "max_participants", null: false
    t.jsonb "metadata"
    t.boolean "private", default: false, null: false
    t.string "prize_pool_model", null: false
    t.string "prize_pool_wei", default: "0", null: false
    t.string "slug"
    t.datetime "started_at"
    t.string "status", default: "draft", null: false
    t.string "title", null: false
    t.bigint "token_id", null: false
    t.integer "total_rounds", null: false
    t.datetime "updated_at", null: false
    t.bigint "winner_id"
    t.index ["created_at"], name: "index_tournaments_on_open_lobby_created_at", order: :desc, where: "(((status)::text = 'registration'::text) AND (private = false))"
    t.index ["creator_id"], name: "index_tournaments_on_creator_id"
    t.index ["game_id", "status"], name: "index_tournaments_on_game_id_and_status"
    t.index ["game_id"], name: "index_tournaments_on_game_id"
    t.index ["invite_code"], name: "index_tournaments_on_invite_code", unique: true, where: "(invite_code IS NOT NULL)"
    t.index ["prize_pool_model"], name: "index_tournaments_on_prize_pool_model"
    t.index ["slug"], name: "index_tournaments_on_slug", unique: true, where: "(slug IS NOT NULL)"
    t.index ["status"], name: "index_tournaments_on_status"
    t.index ["token_id"], name: "index_tournaments_on_token_id"
    t.index ["winner_id"], name: "index_tournaments_on_winner_id"
    t.check_constraint "commission_rate >= 0::numeric AND commission_rate <= 100::numeric", name: "chk_tournaments_commission_rate_range"
    t.check_constraint "invite_code IS NULL OR length(invite_code::text) = 8 AND invite_code::text ~ '^[A-Z0-9]{8}$'::text", name: "chk_tournaments_invite_code_format"
    t.check_constraint "max_participants = ANY (ARRAY[4, 8, 16, 32])", name: "chk_tournaments_max_participants_power_of_2"
    t.check_constraint "private = false OR invite_code IS NOT NULL", name: "chk_tournaments_private_requires_invite_code"
    t.check_constraint "prize_pool_model::text = ANY (ARRAY['per_match'::character varying::text, 'pooled'::character varying::text])", name: "chk_tournaments_prize_pool_model"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying::text, 'registration'::character varying::text, 'locked'::character varying::text, 'in_progress'::character varying::text, 'completed'::character varying::text, 'cancelled'::character varying::text])", name: "chk_tournaments_status_valid"
    t.check_constraint "total_rounds = ANY (ARRAY[2, 3, 4, 5])", name: "chk_tournaments_total_rounds_valid"
  end

  create_table "user_game_settings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "default_in_game_name", null: false
    t.bigint "game_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["game_id"], name: "index_user_game_settings_on_game_id"
    t.index ["user_id", "game_id"], name: "index_user_game_settings_on_user_id_and_game_id", unique: true
    t.index ["user_id"], name: "index_user_game_settings_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "ban_reason"
    t.boolean "banned", default: false, null: false
    t.datetime "created_at", null: false
    t.integer "matches_drawn", default: 0
    t.integer "matches_lost", default: 0
    t.integer "matches_won", default: 0
    t.string "nickname"
    t.string "nonce", null: false
    t.string "starknet_address", null: false
    t.string "total_wagered_wei", default: "0"
    t.string "total_won_wei", default: "0"
    t.decimal "trust_score", precision: 5, scale: 2, default: "100.0", null: false
    t.datetime "updated_at", null: false
    t.index ["starknet_address"], name: "index_users_on_starknet_address", unique: true
  end

  create_table "verifications", force: :cascade do |t|
    t.decimal "confidence_score", precision: 5, scale: 2
    t.datetime "created_at", null: false
    t.string "error_message"
    t.bigint "match_id", null: false
    t.text "raw_ai_response"
    t.string "source"
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.datetime "verified_at"
    t.string "winner_detected"
    t.bigint "winner_user_id"
    t.index ["match_id", "created_at"], name: "index_verifications_on_match_id_and_created_at_desc", order: { created_at: :desc }
    t.index ["match_id"], name: "index_verifications_on_match_id"
    t.index ["status"], name: "index_verifications_on_status"
    t.index ["winner_user_id"], name: "index_verifications_on_winner_user_id"
    t.check_constraint "status::text <> 'confirmed'::text OR winner_user_id IS NOT NULL", name: "chk_verifications_confirmed_has_winner"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "games", "providers"
  add_foreign_key "match_players", "matches"
  add_foreign_key "match_players", "users"
  add_foreign_key "matches", "games"
  add_foreign_key "matches", "tokens"
  add_foreign_key "matches", "users", column: "winner_id"
  add_foreign_key "oracle_transactions", "matches"
  add_foreign_key "oracle_transactions", "verifications"
  add_foreign_key "screenshots", "matches"
  add_foreign_key "screenshots", "users"
  add_foreign_key "support_messages", "support_tickets"
  add_foreign_key "support_tickets", "matches"
  add_foreign_key "support_tickets", "users"
  add_foreign_key "tokens", "chains", on_delete: :cascade
  add_foreign_key "tournament_matches", "matches", on_delete: :nullify
  add_foreign_key "tournament_matches", "tournament_matches", column: "next_match_id", on_delete: :nullify
  add_foreign_key "tournament_matches", "tournament_participants", column: "player1_participant_id", on_delete: :nullify
  add_foreign_key "tournament_matches", "tournament_participants", column: "player2_participant_id", on_delete: :nullify
  add_foreign_key "tournament_matches", "tournament_participants", column: "winner_participant_id", on_delete: :nullify
  add_foreign_key "tournament_matches", "tournaments", on_delete: :cascade
  add_foreign_key "tournament_participants", "tournaments", on_delete: :cascade
  add_foreign_key "tournament_participants", "users", on_delete: :restrict
  add_foreign_key "tournaments", "games", on_delete: :restrict
  add_foreign_key "tournaments", "tokens", on_delete: :restrict
  add_foreign_key "tournaments", "users", column: "creator_id", on_delete: :restrict
  add_foreign_key "tournaments", "users", column: "winner_id", on_delete: :nullify
  add_foreign_key "user_game_settings", "games"
  add_foreign_key "user_game_settings", "users"
  add_foreign_key "verifications", "matches"
  add_foreign_key "verifications", "users", column: "winner_user_id"
end
