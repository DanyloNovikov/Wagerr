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

ActiveRecord::Schema[8.1].define(version: 2026_03_04_200000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_admin_comments", force: :cascade do |t|
    t.integer "author_id"
    t.string "author_type"
    t.text "body"
    t.datetime "created_at", null: false
    t.string "namespace"
    t.integer "resource_id"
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
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_admin_users_on_reset_password_token", unique: true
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
    t.boolean "private", default: false, null: false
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

  create_table "tokens", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "code", null: false
    t.string "contract_address", null: false
    t.datetime "created_at", null: false
    t.integer "decimals", default: 18, null: false
    t.string "logo_url"
    t.string "name", null: false
    t.string "network", default: "all", null: false
    t.integer "position", default: 0, null: false
    t.string "symbol", null: false
    t.datetime "updated_at", null: false
    t.index ["active", "network"], name: "index_tokens_on_active_and_network"
    t.index ["code"], name: "index_tokens_on_code", unique: true
    t.index ["contract_address"], name: "index_tokens_on_contract_address", unique: true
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
  add_foreign_key "user_game_settings", "games"
  add_foreign_key "user_game_settings", "users"
  add_foreign_key "verifications", "matches"
  add_foreign_key "verifications", "users", column: "winner_user_id"
end
