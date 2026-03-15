# StarkZeal Schema Optimizer Memory

## Project Snapshot (as of 2026-03-04)

Schema version: 2026_03_01_150700 (migration 20260304120000 pending — not yet run)
Rails 8.1.2, PostgreSQL, Solid Queue/Cache/Cable

## Key Tables & Relationships

- users (bigint PK) — starknet_address (unique), nonce, trust_score, banned, stats counters
- matches (bigint PK, integer game_id/winner_id, bigint token_id) — FK types are MIXED (integer vs bigint)
- match_players (bigint PK, integer match_id/user_id) — FK columns are integer, but users/matches are bigint PKs — TYPE MISMATCH
- verifications (bigint PK, integer match_id/winner_user_id) — same integer/bigint mismatch
- oracle_transactions (bigint PK, integer match_id/verification_id) — same mismatch
- screenshots (bigint PK, integer match_id/user_id) — same mismatch
- games (bigint PK, bigint provider_id) — OK
- tokens (bigint PK) — OK
- chains (bigint PK) — OK
- providers (bigint PK) — OK
- user_game_settings (bigint PK, bigint user_id/game_id) — OK

## Critical Issues Found (Initial Audit 2026-03-04)

See schema-audit.md for full detail. Summary:

1. FK type mismatch: match_players/verifications/oracle_transactions/screenshots use INTEGER for FK columns that reference BIGINT PKs
2. matches.token_id is nullable (null: true) — a match should always have a token
3. No DB-level CHECK constraints for status/role/result enum columns (only Rails validations)
4. No partial or composite index for the open_lobby scope subquery (role + deposited on match_players)
5. matches.metadata is json not jsonb — no GIN indexing possible
6. oracle_transactions.payload is json not jsonb — same
7. verifications.winner_user_id has no NOT NULL enforcement when status='confirmed'
8. users.banned has no NOT NULL constraint (nullable boolean in DB)
9. No index on matches.created_at (used in ORDER BY, time-range queries in ExpireMatchesJob)
10. No index on match_players.deposited (queried frequently)
11. No index on match_players.role (queried by find_by role everywhere)
12. games.active has no index (used in scopes)
13. oracle_transactions.status has no index (queried by admin dashboard)
14. verifications.status has no index (queried by admin dashboard)
15. screenshots.status has no index
16. Chain.only_one_active_chain validation is app-level only — no DB partial unique index
17. Migration 20260301115754 drops columns without the ignored_columns safety pattern
18. open_lobby scope uses a correlated subquery that will become slow at scale

## Remediation Migration

`db/migrate/20260304120000_fix_schema_issues.rb` addresses all critical/high issues:
- Fixes 10 integer FK columns → bigint (drop FK, change_column, re-add FK pattern)
- Converts matches.metadata and oracle_transactions.payload from json → jsonb
- Adds NOT NULL to matches.token_id (backfills from lowest-position active token)
- Adds NOT NULL to users.banned (backfills NULLs → false)
- 7 new indexes: composite on match_players(role,deposited,match_id), matches(status,created_at DESC),
  matches(status,updated_at), verifications(status), verifications(match_id,created_at DESC),
  oracle_transactions(status,action), screenshots(status)
- Partial unique index on chains WHERE active = true (enforces single-active-chain rule)
- CHECK constraint on verifications: winner_user_id IS NOT NULL when status = 'confirmed'
- Unique partial index on oracle_transactions(match_id,action) WHERE status IN ('pending','confirmed')

Uses up/down (not change). FK rebuild pattern: remove_foreign_key → change_column → add_foreign_key.

## Migration Pattern Notes

- Migrations do NOT use `# frozen_string_literal: true` (violation of project convention)
- Migrations do NOT use `# db/migrate/...` path comment (violation of project convention)
- Foreign keys on matches, match_players etc. are created WITHOUT explicit on_delete: option
- remove_column in AddTokenToMatchesAndRemoveCurrency is not safely reversible (no type/options)
- FK rebuild pattern for type changes: remove_foreign_key(table, column:) → change_column → add_foreign_key
- Partial unique index for boolean WHERE clause must use execute + raw CREATE UNIQUE INDEX (add_index :where does not support all PG WHERE syntax via ActiveRecord for non-standard predicates)
- Concurrent index creation requires disable_ddl_transaction! — cannot run inside a DDL transaction
- add_check_constraint supports validate: true and is reversible via change; raw execute needed for POSIX regex (~) operators
- open_lobby scope optimal index: partial on (created_at DESC) WHERE (status='waiting' AND private=false) — not a composite (status, private) index

## Tournament Feature (2026-03-04)

- tournaments / tournament_participants / tournament_matches — all bigint FKs (no type mismatch)
- BracketGenerator: 77 individual SQL statements for 32-bracket — should use insert_all + upsert_all
- Registrar: pessimistic lock on tournaments row is correct but does NOT re-check full? inside the lock — race condition allows over-registration
- AdvancementEngine round_complete check: uses (tournament_id, round_number) index, then filters bye/winner in heap — partial composite index on (tournament_id, round_number, winner_participant_id) WHERE bye=false added in 20260304220000
- open_lobby scope on tournaments: same pattern as matches — replaced (status,created_at) composite with partial index WHERE (status='registration' AND private=false)
- winner_participant_id CHECK: (bye=true) OR (winner IS NULL) OR (winner = player1 OR player2) — enforces referential correctness within the row
- generate_unique_invite_code cross-checks Match.exists? — cross-table uniqueness NOT enforced at DB level; code-level check is defensive noise unless global uniqueness is actually required
- counter cache opportunity: Tournament#full? and #participants_count both COUNT tournament_participants — duplicated query if both rendered together
- Corrective migration: db/migrate/20260304220000_fix_tournament_schema_issues.rb

## Private Matches Feature (2026-03-04)

- matches.private boolean, default: false, null: false — added in 20260304190000
- matches.invite_code string — generated by generate_invite_code! as SecureRandom.alphanumeric(8).upcase
- Partial unique index on invite_code WHERE invite_code IS NOT NULL is correct
- generate_invite_code! has a TOCTOU race: application-level exists? check before update!; the DB index will raise RecordNotUnique on collision but the service does not rescue it — code review issue
- Corrective migration 20260304200000 adds: CHECK invite_code format (length=8, [A-Z0-9]), CHECK private=false OR invite_code IS NOT NULL, partial index on created_at DESC WHERE (status='waiting' AND private=false)
- LobbyBroadcastable already guards broadcast_lobby_prepend with return if self.private? — correct

## Support Tickets Feature (2026-03-05, schema version 2026_03_05_210002)

### Tables
- support_tickets (bigint PK, bigint user_id NOT NULL, bigint match_id nullable, string status NOT NULL default 'open', string subject NOT NULL)
- support_messages (bigint PK, bigint support_ticket_id NOT NULL, bigint sender_id NOT NULL, string sender_type NOT NULL, text body NOT NULL, created_at only — no updated_at)

### Indexes in place
- support_tickets: status (plain), user_id (plain), match_id (plain)
- Partial unique on user_id WHERE status IN ('open','in_progress') — correct, enforces one active ticket per user
- support_messages: (support_ticket_id, created_at) composite — correct for message history queries
- (sender_type, sender_id) — correct for polymorphic sender

### Issues found (2026-03-13 audit)
1. support_messages has no updated_at column — migration intentionally uses `t.datetime :created_at, null: false` only; immutable by design (before_update raises ReadOnlyRecord). Acceptable.
2. support_tickets.match_id FK has no on_delete: option (defaults to RESTRICT in PG) — but match deletion is prevented by match.rb `has_many :support_tickets` with dependent: :destroy on user, not on match. FK to matches should be on_delete: :nullify (match can be deleted without destroying the ticket).
3. support_tickets.user_id FK has no on_delete: option — should be :cascade (deleting a user should delete their tickets). User model has `has_many :support_tickets, dependent: :destroy` — Rails handles it but DB FK does not enforce.
4. support_messages FK to support_tickets has no on_delete: option — should be :cascade.
5. No CHECK constraint on support_messages.sender_type — actually IS there (chk_support_messages_sender_type). OK.
6. No CHECK constraint on support_tickets.status — actually IS there (chk_support_tickets_status). OK.
7. No index on support_tickets.updated_at — used in for_admin scope `.order(updated_at: :desc)`. Admin panel will do seq scan sorted by updated_at as tickets grow.
8. 20260305210001_add_resolution_notes_to_matches.rb is missing `# frozen_string_literal: true` (project convention violation).
9. matches.commission_rate is nullable (no null: false in schema line 133) — tournaments.commission_rate is NOT NULL (line 293). Inconsistency.
10. users counter columns (matches_won, matches_lost, matches_drawn, total_wagered_wei, total_won_wei) all lack NOT NULL constraints.

### Admin panel N+1 in bracket show view
tournaments.rb bracket panel: includes(:match, :player1_participant, :player2_participant, :winner_participant) but then calls .user on each participant — users are NOT included. This triggers N+1 (up to 3 queries per match row × total bracket matches).
Fix: include participant users via { player1_participant: :user, player2_participant: :user, winner_participant: :user }

### Admin user show page
support_tickets_count query is a plain COUNT — hits the partial unique index fine. Acceptable.
match_players.joins(:match).where(matches: {status: 'disputed'}).count — no index on match_players to filter by match status; hits match_players index on match_id then joins matches. Acceptable for admin-only.

## Migration Convention Violations (updated 2026-03-13)
- 20260305210001_add_resolution_notes_to_matches.rb missing `# frozen_string_literal: true`
- Same migration also missing `# db/migrate/...` path comment
- All pre-20260304 migrations were missing frozen_string_literal (pre-existing issue)
