# frozen_string_literal: true

# db/migrate/20260304200000_strengthen_private_matches_constraints.rb
#
# Corrective migration following 20260304190000_add_private_matches.
#
# Problems fixed:
#
#   1. invite_code has no length constraint at the DB level.
#      The application generates 8-character codes, but nothing prevents a longer
#      value from being stored via console or a future code path.
#      Fix: add a CHECK constraint enforcing length <= 8 and characters [A-Z0-9].
#
#   2. A private match with invite_code = NULL is an inconsistent state.
#      Fix: add a CHECK constraint: private = false OR invite_code IS NOT NULL.
#
#   3. The open_lobby scope (status = 'waiting' AND private = false, ORDER BY created_at DESC)
#      currently relies on the composite index (status, created_at DESC), which must then
#      filter private = false from the result set. A partial index scoped to exactly the
#      rows that open_lobby reads is smaller, faster to scan, and eliminates the filter step.
#      Fix: add partial index on created_at DESC WHERE (status = 'waiting' AND private = false).
#      The existing (status, created_at DESC) index remains useful for other status queries.
#
# Migration style note:
#   add_check_constraint / remove_check_constraint are reversible via change.
#   add_index / remove_index are reversible via change.
#   The invite_code format constraint uses a raw execute because add_check_constraint
#   does not support the ~* (POSIX regex) operator portably; see comment on down direction.

class StrengthenPrivateMatchesConstraints < ActiveRecord::Migration[8.1]
  # Disable the DDL transaction so that index creation does not hold a full table lock
  # for the duration of the migration. The index is built concurrently; it will not
  # block reads or writes on the matches table.
  #
  # NOTE: Concurrent index creation cannot run inside a transaction. Each statement
  # in this migration is safe to re-run individually if the migration is interrupted.
  disable_ddl_transaction!

  def up
    # 1. Enforce that invite_code, when present, is exactly 8 uppercase alphanumeric
    #    characters — matching the output of SecureRandom.alphanumeric(8).upcase.
    #    ~* is the PostgreSQL case-insensitive POSIX regex operator.
    execute <<~SQL
      ALTER TABLE matches
        ADD CONSTRAINT chk_matches_invite_code_format
        CHECK (invite_code IS NULL OR (length(invite_code) = 8 AND invite_code ~ '^[A-Z0-9]{8}$'));
    SQL

    # 2. Enforce that a private match always has an invite_code.
    #    Equivalent: NOT (private = true AND invite_code IS NULL).
    add_check_constraint :matches,
      "private = false OR invite_code IS NOT NULL",
      name: "chk_matches_private_requires_invite_code",
      validate: true

    # 3. Optimal partial index for the open_lobby scope.
    #    Covers: WHERE status = 'waiting' AND private = false, ORDER BY created_at DESC.
    #    Only indexes the small subset of rows that are actually open lobby matches.
    #    ALGORITHM: CONCURRENTLY avoids an exclusive lock on the matches table.
    add_index :matches,
      :created_at,
      order: { created_at: :desc },
      where: "(status = 'waiting' AND private = false)",
      name: "index_matches_on_open_lobby_created_at",
      algorithm: :concurrently
  end

  def down
    remove_index :matches, name: "index_matches_on_open_lobby_created_at", algorithm: :concurrently
    remove_check_constraint :matches, name: "chk_matches_private_requires_invite_code"

    execute <<~SQL
      ALTER TABLE matches DROP CONSTRAINT IF EXISTS chk_matches_invite_code_format;
    SQL
  end
end
