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
