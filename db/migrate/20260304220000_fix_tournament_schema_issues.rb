# frozen_string_literal: true

# db/migrate/20260304220000_fix_tournament_schema_issues.rb
#
# Corrective migration for all high and medium severity issues found in the
# tournament schema audit of 2026-03-04.
#
# Uses up/down because several operations (foreign key rebuild, partial index
# replacement, CHECK additions) cannot be expressed with a reversible change block.
#
# Issue list addressed:
#   1.  on_delete: missing on all 4 tournaments FKs → :restrict / :nullify
#   2.  commission_rate NOT NULL missing on tournaments
#   3.  total_rounds CHECK IN (2,3,4,5)
#   4.  status CHECK on tournaments
#   5.  commission_rate range CHECK [0, 100]
#   6.  invite_code format CHECK on tournaments (mirrors matches table)
#   7.  open_lobby optimal partial index (replaces composite)
#   8.  prize_pool_model plain index
#   10. on_delete: missing on tournament_participants FKs → :cascade / :restrict
#   12. Partial index on tournament_participants.deposited WHERE deposited = false
#   13. Index on tournament_participants.eliminated_at_round
#   14. on_delete: missing on tournament_matches.tournament_id → :cascade
#   15. on_delete: missing on participant FKs → :nullify
#   16. on_delete: missing on tournament_matches.match_id → :nullify
#   17. on_delete: missing on tournament_matches.next_match_id → :nullify
#   18. CHECK round_number > 0 AND slot_number > 0
#   19. CHECK winner is one of the two players (or bye)
#   27. Registrar lock gap: NOT addressed here (code fix required in service, documented below)
#
# NOTE: Issue 27 (Registrar not re-checking full? inside lock) requires a code
# change in app/services/tournaments/registrar.rb, not a migration.
# The migration cannot enforce a max-participants cap at the DB level because
# tournament_participants.count compared to tournaments.max_participants is a
# cross-table constraint that PostgreSQL cannot express as a table CHECK.
# A trigger could enforce it but is outside this project's conventions.

class FixTournamentSchemaIssues < ActiveRecord::Migration[8.1]
  def up
    # ------------------------------------------------------------------
    # TOURNAMENTS TABLE
    # ------------------------------------------------------------------

    # Issue 2: commission_rate NOT NULL (default already exists)
    change_column_null :tournaments, :commission_rate, false

    # Issue 3: total_rounds must be log2 of a power-of-2 participant count
    add_check_constraint :tournaments,
      "total_rounds IN (2, 3, 4, 5)",
      name: "chk_tournaments_total_rounds_valid"

    # Issue 4: status must be one of the AASM-defined states
    add_check_constraint :tournaments,
      "status IN ('draft', 'registration', 'locked', 'in_progress', 'completed', 'cancelled')",
      name: "chk_tournaments_status_valid"

    # Issue 5: commission_rate in [0, 100]
    add_check_constraint :tournaments,
      "commission_rate >= 0 AND commission_rate <= 100",
      name: "chk_tournaments_commission_rate_range"

    # Issue 6: invite_code format matches matches table (8 chars, [A-Z0-9])
    # Uses execute because the POSIX regex operator (~) is not supported by
    # add_check_constraint's expression sanitiser in all Rails versions.
    execute <<~SQL
      ALTER TABLE tournaments
        ADD CONSTRAINT chk_tournaments_invite_code_format
        CHECK (
          invite_code IS NULL
          OR (length(invite_code) = 8 AND invite_code ~ '^[A-Z0-9]{8}$')
        );
    SQL

    # Issue 1a: Rebuild FKs with explicit on_delete semantics.
    # game_id, token_id, creator_id → :restrict  (must not delete referenced rows)
    # winner_id → :nullify (user deletion should clear the win record, not block)
    #
    # t.references creates the index automatically; we only need to manage FKs.
    remove_foreign_key :tournaments, column: :game_id
    remove_foreign_key :tournaments, column: :token_id
    remove_foreign_key :tournaments, column: :creator_id
    remove_foreign_key :tournaments, column: :winner_id

    add_foreign_key :tournaments, :games,  column: :game_id,    on_delete: :restrict
    add_foreign_key :tournaments, :tokens, column: :token_id,   on_delete: :restrict
    add_foreign_key :tournaments, :users,  column: :creator_id, on_delete: :restrict
    add_foreign_key :tournaments, :users,  column: :winner_id,  on_delete: :nullify

    # Issue 7: Replace composite open_lobby index with a partial index.
    # The open_lobby scope is: WHERE status='registration' AND private=false ORDER BY created_at DESC
    # A partial index pre-filters both predicates; the planner gets an index-only
    # scan on created_at DESC with no extra heap filter for private.
    remove_index :tournaments, name: "index_tournaments_on_open_lobby"
    execute <<~SQL
      CREATE INDEX index_tournaments_on_open_lobby_created_at
        ON tournaments (created_at DESC)
        WHERE (status = 'registration' AND private = false);
    SQL

    # Issue 8: plain index for prize_pool_model (used in admin/reporting queries)
    add_index :tournaments, :prize_pool_model, name: "index_tournaments_on_prize_pool_model"

    # ------------------------------------------------------------------
    # TOURNAMENT_PARTICIPANTS TABLE
    # ------------------------------------------------------------------

    # Issue 10: Rebuild FKs with explicit on_delete semantics.
    # tournament_id → :cascade (participant roster is owned by the tournament)
    # user_id → :restrict (cannot delete a user while they are registered)
    remove_foreign_key :tournament_participants, column: :tournament_id
    remove_foreign_key :tournament_participants, column: :user_id

    add_foreign_key :tournament_participants, :tournaments, column: :tournament_id, on_delete: :cascade
    add_foreign_key :tournament_participants, :users,       column: :user_id,       on_delete: :restrict

    # Issue 11: eliminated_at_round must be a positive round number
    add_check_constraint :tournament_participants,
      "eliminated_at_round IS NULL OR eliminated_at_round > 0",
      name: "chk_tournament_participants_eliminated_at_round_positive"

    # Issue 12: Partial index on deposited = false (deposit polling queries)
    execute <<~SQL
      CREATE INDEX index_tournament_participants_on_undeposited
        ON tournament_participants (tournament_id, id)
        WHERE (deposited = false);
    SQL

    # Issue 13: Index for leaderboard / elimination queries
    add_index :tournament_participants, :eliminated_at_round,
      name: "index_tournament_participants_on_eliminated_at_round",
      where: "eliminated_at_round IS NOT NULL"

    # ------------------------------------------------------------------
    # TOURNAMENT_MATCHES TABLE
    # ------------------------------------------------------------------

    # Issues 14-17: Rebuild all FKs with explicit on_delete semantics.
    remove_foreign_key :tournament_matches, column: :tournament_id
    remove_foreign_key :tournament_matches, column: :match_id
    remove_foreign_key :tournament_matches, column: :player1_participant_id
    remove_foreign_key :tournament_matches, column: :player2_participant_id
    remove_foreign_key :tournament_matches, column: :winner_participant_id
    remove_foreign_key :tournament_matches, column: :next_match_id

    # tournament_id → :cascade (bracket is owned by the tournament)
    add_foreign_key :tournament_matches, :tournaments,
      column: :tournament_id, on_delete: :cascade

    # match_id → :nullify (destroying a Match clears the bracket slot, not the bracket)
    add_foreign_key :tournament_matches, :matches,
      column: :match_id, on_delete: :nullify

    # participant columns → :nullify (cancelled registrations clear the bracket slot)
    add_foreign_key :tournament_matches, :tournament_participants,
      column: :player1_participant_id, on_delete: :nullify
    add_foreign_key :tournament_matches, :tournament_participants,
      column: :player2_participant_id, on_delete: :nullify
    add_foreign_key :tournament_matches, :tournament_participants,
      column: :winner_participant_id, on_delete: :nullify

    # next_match_id self-referential → :nullify (deleting a later-round match clears
    # the forward pointer from an earlier-round match)
    add_foreign_key :tournament_matches, :tournament_matches,
      column: :next_match_id, on_delete: :nullify

    # Issue 18: round_number and slot_number must be positive
    add_check_constraint :tournament_matches,
      "round_number > 0",
      name: "chk_tournament_matches_round_number_positive"
    add_check_constraint :tournament_matches,
      "slot_number > 0",
      name: "chk_tournament_matches_slot_number_positive"

    # Issue 19: winner must be one of the two registered players (or the match is a bye).
    # When bye = true the winner is set without an opponent, so we exempt that case.
    # Also exempt NULL winner (match not yet resolved).
    add_check_constraint :tournament_matches,
      "(winner_participant_id IS NULL)
       OR (bye = true)
       OR (winner_participant_id = player1_participant_id)
       OR (winner_participant_id = player2_participant_id)",
      name: "chk_tournament_matches_winner_is_a_player"

    # Issue 20: Replace full winner_participant_id index with a smaller partial one.
    # For most of a bracket's life, winner_participant_id is NULL. The partial index
    # is tiny and serves advancement lookups perfectly.
    remove_index :tournament_matches,
      name: "index_tournament_matches_on_winner_participant_id"
    add_index :tournament_matches, :winner_participant_id,
      name: "index_tournament_matches_on_winner_participant_id",
      where: "winner_participant_id IS NOT NULL"

    # Issue 28: Composite partial index for round-completion check in AdvancementEngine.
    # Query: WHERE tournament_id=? AND round_number=? AND bye=false AND winner_participant_id IS NULL
    # Partial on bye=false avoids including bye rows (which always have a winner set and
    # are never part of the "round complete?" check).
    execute <<~SQL
      CREATE INDEX index_tournament_matches_on_round_completion_check
        ON tournament_matches (tournament_id, round_number, winner_participant_id)
        WHERE (bye = false);
    SQL
  end

  def down
    # ------------------------------------------------------------------
    # TOURNAMENT_MATCHES rollback
    # ------------------------------------------------------------------
    execute "DROP INDEX IF EXISTS index_tournament_matches_on_round_completion_check;"

    remove_index :tournament_matches,
      name: "index_tournament_matches_on_winner_participant_id"
    add_index :tournament_matches, :winner_participant_id,
      name: "index_tournament_matches_on_winner_participant_id"

    remove_check_constraint :tournament_matches, name: "chk_tournament_matches_winner_is_a_player"
    remove_check_constraint :tournament_matches, name: "chk_tournament_matches_slot_number_positive"
    remove_check_constraint :tournament_matches, name: "chk_tournament_matches_round_number_positive"

    remove_foreign_key :tournament_matches, column: :next_match_id
    remove_foreign_key :tournament_matches, column: :winner_participant_id
    remove_foreign_key :tournament_matches, column: :player2_participant_id
    remove_foreign_key :tournament_matches, column: :player1_participant_id
    remove_foreign_key :tournament_matches, column: :match_id
    remove_foreign_key :tournament_matches, column: :tournament_id

    add_foreign_key :tournament_matches, :tournament_matches, column: :next_match_id
    add_foreign_key :tournament_matches, :tournament_participants, column: :winner_participant_id
    add_foreign_key :tournament_matches, :tournament_participants, column: :player2_participant_id
    add_foreign_key :tournament_matches, :tournament_participants, column: :player1_participant_id
    add_foreign_key :tournament_matches, :matches, column: :match_id
    add_foreign_key :tournament_matches, :tournaments, column: :tournament_id

    # ------------------------------------------------------------------
    # TOURNAMENT_PARTICIPANTS rollback
    # ------------------------------------------------------------------
    execute "DROP INDEX IF EXISTS index_tournament_participants_on_undeposited;"

    remove_index :tournament_participants,
      name: "index_tournament_participants_on_eliminated_at_round"
    remove_check_constraint :tournament_participants,
      name: "chk_tournament_participants_eliminated_at_round_positive"

    remove_foreign_key :tournament_participants, column: :user_id
    remove_foreign_key :tournament_participants, column: :tournament_id

    add_foreign_key :tournament_participants, :users,       column: :user_id
    add_foreign_key :tournament_participants, :tournaments, column: :tournament_id

    # ------------------------------------------------------------------
    # TOURNAMENTS rollback
    # ------------------------------------------------------------------
    remove_index :tournaments, name: "index_tournaments_on_prize_pool_model"

    execute "DROP INDEX IF EXISTS index_tournaments_on_open_lobby_created_at;"
    add_index :tournaments, [ :status, :created_at ], order: { created_at: :desc },
              name: "index_tournaments_on_open_lobby"

    remove_foreign_key :tournaments, column: :winner_id
    remove_foreign_key :tournaments, column: :creator_id
    remove_foreign_key :tournaments, column: :token_id
    remove_foreign_key :tournaments, column: :game_id

    add_foreign_key :tournaments, :users,  column: :winner_id
    add_foreign_key :tournaments, :users,  column: :creator_id
    add_foreign_key :tournaments, :tokens, column: :token_id
    add_foreign_key :tournaments, :games,  column: :game_id

    execute "ALTER TABLE tournaments DROP CONSTRAINT IF EXISTS chk_tournaments_invite_code_format;"
    remove_check_constraint :tournaments, name: "chk_tournaments_commission_rate_range"
    remove_check_constraint :tournaments, name: "chk_tournaments_status_valid"
    remove_check_constraint :tournaments, name: "chk_tournaments_total_rounds_valid"

    change_column_null :tournaments, :commission_rate, true
  end
end
