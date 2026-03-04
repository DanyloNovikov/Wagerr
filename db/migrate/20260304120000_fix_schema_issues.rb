# frozen_string_literal: true

# db/migrate/20260304120000_fix_schema_issues.rb
#
# Omnibus schema correction migration.
#
# Uses up/down (not change) because:
#   - Column type changes (integer → bigint) require dropping and re-adding FK constraints,
#     which is not expressible with reversible `change`.
#   - json → jsonb type changes require a USING cast that `change` cannot auto-reverse.
#   - Adding NOT NULL constraints requires a data backfill step that must be undone manually.
#   - A CHECK constraint added via execute must be dropped via execute in down.
#
# Deployment order for column-removal safety is not relevant here (we are only adding /
# strengthening constraints and fixing types, not removing columns).
#
# Section map:
#   A. FK type fixes      — integer → bigint on 5 tables (10 columns)
#   B. json → jsonb       — matches.metadata, oracle_transactions.payload
#   C. NOT NULL fixes      — matches.token_id, users.banned
#   D. New indexes         — composite + partial + covering indexes
#   E. Partial unique      — chains WHERE active = true
#   F. CHECK constraint    — verifications.winner_user_id when status = 'confirmed'
#   G. Unique partial      — oracle_transactions (match_id, action) WHERE status in active set

class FixSchemaIssues < ActiveRecord::Migration[8.1]
  # ---------------------------------------------------------------------------
  # Helpers — keep SQL literals DRY and easy to read
  # ---------------------------------------------------------------------------

  # All FK definitions that need to be rebuilt because their column type changes.
  # Structure: { table, column, references_table, references_column }
  # on_delete: is intentionally omitted to match the existing schema (which has no
  # on_delete option on any of these FKs). Adding on_delete: here would be a
  # behavioural change beyond the scope of this migration.
  FK_CHANGES = [
    { table: "match_players",       column: "match_id",         ref_table: "matches",       ref_col: "id" },
    { table: "match_players",       column: "user_id",          ref_table: "users",         ref_col: "id" },
    { table: "verifications",       column: "match_id",         ref_table: "matches",       ref_col: "id" },
    { table: "verifications",       column: "winner_user_id",   ref_table: "users",         ref_col: "id" },
    { table: "oracle_transactions", column: "match_id",         ref_table: "matches",       ref_col: "id" },
    { table: "oracle_transactions", column: "verification_id",  ref_table: "verifications", ref_col: "id" },
    { table: "screenshots",         column: "match_id",         ref_table: "matches",       ref_col: "id" },
    { table: "screenshots",         column: "user_id",          ref_table: "users",         ref_col: "id" },
    { table: "matches",             column: "game_id",          ref_table: "games",         ref_col: "id" },
    { table: "matches",             column: "winner_id",        ref_table: "users",         ref_col: "id" }
  ].freeze

  def up
    # -------------------------------------------------------------------------
    # A. Fix FK column type mismatches: integer → bigint
    #
    # PostgreSQL will not change the type of a column that is referenced by a
    # foreign key constraint while the constraint exists. The safest sequence is:
    #   1. Drop the FK constraint.
    #   2. Change the column type (USING cast is safe for integer → bigint).
    #   3. Re-add the FK constraint.
    # -------------------------------------------------------------------------
    FK_CHANGES.each do |fk|
      # Derive the conventional Rails FK name: fk_rails_<10-char-hash>
      # Rather than computing hashes, use remove_foreign_key which resolves by
      # column name and is idempotent-safe if the FK was already removed.
      remove_foreign_key fk[:table], column: fk[:column]
      change_column fk[:table], fk[:column], :bigint
      add_foreign_key fk[:table], fk[:ref_table], column: fk[:column], primary_key: fk[:ref_col]
    end

    # -------------------------------------------------------------------------
    # B. Change json → jsonb
    #
    # USING column::jsonb re-parses stored JSON text into binary JSONB format.
    # This is a full table rewrite in PostgreSQL — safe for < ~50M row tables,
    # but takes an AccessExclusiveLock. On a large production table, consider
    # doing this during a maintenance window or using a shadow-column approach.
    # -------------------------------------------------------------------------
    execute <<~SQL
      ALTER TABLE matches
        ALTER COLUMN metadata TYPE jsonb USING metadata::jsonb;
    SQL

    execute <<~SQL
      ALTER TABLE oracle_transactions
        ALTER COLUMN payload TYPE jsonb USING payload::jsonb;
    SQL

    # -------------------------------------------------------------------------
    # C. Fix nullable columns
    #
    # C1 — matches.token_id: backfill NULLs with the lowest-id active token
    #      (STRK in seed data) before applying NOT NULL. If no tokens exist yet
    #      (test env fresh db), backfill is skipped and the constraint is still
    #      added (no NULLs to worry about if the table is also empty).
    # -------------------------------------------------------------------------
    execute <<~SQL
      UPDATE matches
      SET token_id = (SELECT id FROM tokens WHERE active = true ORDER BY position ASC, id ASC LIMIT 1)
      WHERE token_id IS NULL;
    SQL

    change_column_null :matches, :token_id, false

    # C2 — users.banned: column already has default: false. Backfill any
    #      existing NULLs (defensive — should be zero rows in practice).
    execute "UPDATE users SET banned = false WHERE banned IS NULL;"
    change_column_null :users, :banned, false

    # -------------------------------------------------------------------------
    # D. Add missing indexes
    # -------------------------------------------------------------------------

    # D1 — Composite index on match_players for the open_lobby scope subquery
    #      and the both_deposited? / ExpireMatchesJob helpers.
    #      Column order: (role, deposited, match_id) — role has lowest cardinality
    #      so it filters first, then deposited narrows further, match_id is the
    #      payload column needed for the IN (SELECT match_id ...) projection.
    add_index :match_players, %i[role deposited match_id],
              name: "index_match_players_on_role_deposited_match_id"

    # D2 — Composite index on matches for lobby listing + ExpireMatchesJob.
    #      (status, created_at DESC) lets PostgreSQL satisfy
    #      WHERE status = 'waiting' ORDER BY created_at DESC without a sort step.
    add_index :matches, %i[status created_at],
              order: { created_at: :desc },
              name: "index_matches_on_status_and_created_at_desc"

    # D3 — Composite index on matches for the expiry job:
    #      WHERE status = 'pending_deposits' AND updated_at < X
    add_index :matches, %i[status updated_at],
              name: "index_matches_on_status_and_updated_at"

    # D4 — verifications.status for admin dashboard counts and scopes
    add_index :verifications, :status,
              name: "index_verifications_on_status"

    # D5 — Composite on verifications (match_id, created_at DESC) for
    #      OracleSettlementJob: match.verifications.order(created_at: :desc).first
    add_index :verifications, %i[match_id created_at],
              order: { created_at: :desc },
              name: "index_verifications_on_match_id_and_created_at_desc"

    # D6 — oracle_transactions (status, action) for admin dashboard queries
    add_index :oracle_transactions, %i[status action],
              name: "index_oracle_transactions_on_status_and_action"

    # D7 — screenshots.status (consistent with other status columns)
    add_index :screenshots, :status,
              name: "index_screenshots_on_status"

    # -------------------------------------------------------------------------
    # E. Partial unique index: only one active chain at a time
    #
    # Enforces the Chain#only_one_active_chain business rule at the database
    # level. A partial unique index WHERE active = true ensures that at most one
    # row can have active = true, regardless of how the row is written (console,
    # bulk update, concurrent admin actions). Inactive chains are not indexed,
    # keeping the index tiny.
    # -------------------------------------------------------------------------
    execute <<~SQL
      CREATE UNIQUE INDEX index_chains_on_active_true
        ON chains (active)
        WHERE active = true;
    SQL

    # -------------------------------------------------------------------------
    # F. CHECK constraint: verifications.winner_user_id must be set when
    #    status = 'confirmed'. This closes the gap identified in M7 — a
    #    confirmed verification without a winner is an invalid data state.
    # -------------------------------------------------------------------------
    execute <<~SQL
      ALTER TABLE verifications
        ADD CONSTRAINT chk_verifications_confirmed_has_winner
        CHECK (
          status != 'confirmed' OR winner_user_id IS NOT NULL
        );
    SQL

    # -------------------------------------------------------------------------
    # G. Unique partial index: prevent duplicate active oracle_transactions
    #    for the same (match_id, action) pair.
    #
    # Two 'pending' or 'confirmed' settlement transactions for the same match
    # would cause a double-spend. This index enforces uniqueness only for the
    # active statuses; historical 'failed' / 'signed' / 'submitted' rows are
    # excluded so retries after failure are allowed.
    # -------------------------------------------------------------------------
    execute <<~SQL
      CREATE UNIQUE INDEX index_oracle_transactions_on_match_action_active
        ON oracle_transactions (match_id, action)
        WHERE status IN ('pending', 'confirmed');
    SQL
  end

  def down
    # -------------------------------------------------------------------------
    # G. Drop oracle_transactions unique partial index
    # -------------------------------------------------------------------------
    execute "DROP INDEX IF EXISTS index_oracle_transactions_on_match_action_active;"

    # -------------------------------------------------------------------------
    # F. Drop verifications CHECK constraint
    # -------------------------------------------------------------------------
    execute <<~SQL
      ALTER TABLE verifications
        DROP CONSTRAINT IF EXISTS chk_verifications_confirmed_has_winner;
    SQL

    # -------------------------------------------------------------------------
    # E. Drop partial unique index on chains
    # -------------------------------------------------------------------------
    execute "DROP INDEX IF EXISTS index_chains_on_active_true;"

    # -------------------------------------------------------------------------
    # D. Remove added indexes
    # -------------------------------------------------------------------------
    remove_index :screenshots,         name: "index_screenshots_on_status"
    remove_index :oracle_transactions, name: "index_oracle_transactions_on_status_and_action"
    remove_index :verifications,       name: "index_verifications_on_match_id_and_created_at_desc"
    remove_index :verifications,       name: "index_verifications_on_status"
    remove_index :matches,             name: "index_matches_on_status_and_updated_at"
    remove_index :matches,             name: "index_matches_on_status_and_created_at_desc"
    remove_index :match_players,       name: "index_match_players_on_role_deposited_match_id"

    # -------------------------------------------------------------------------
    # C. Restore nullable columns
    #    NOTE: this does not restore NULL values — rows that were backfilled
    #    will retain their assigned token_id / banned = false values.
    # -------------------------------------------------------------------------
    change_column_null :users, :banned, true
    change_column_null :matches, :token_id, true

    # -------------------------------------------------------------------------
    # B. Revert jsonb → json
    #    USING cast converts binary JSONB back to text JSON.
    # -------------------------------------------------------------------------
    execute <<~SQL
      ALTER TABLE oracle_transactions
        ALTER COLUMN payload TYPE json USING payload::text::json;
    SQL

    execute <<~SQL
      ALTER TABLE matches
        ALTER COLUMN metadata TYPE json USING metadata::text::json;
    SQL

    # -------------------------------------------------------------------------
    # A. Revert bigint → integer for FK columns
    #    Drops FK, downcasts column, re-adds FK pointing back to the same table.
    #    Truncation risk: any IDs > 2,147,483,647 will error at cast time.
    # -------------------------------------------------------------------------
    FK_CHANGES.each do |fk|
      remove_foreign_key fk[:table], column: fk[:column]
      change_column fk[:table], fk[:column], :integer
      add_foreign_key fk[:table], fk[:ref_table], column: fk[:column], primary_key: fk[:ref_col]
    end
  end
end
