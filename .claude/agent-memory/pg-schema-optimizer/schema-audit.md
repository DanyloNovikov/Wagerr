# Schema Audit — 2026-03-04

## Tables audited
matches, match_players, users, verifications, oracle_transactions, screenshots,
games, tokens, chains, providers, user_game_settings

---

## Issue Catalogue

### CRITICAL

**C1 — FK column type mismatch (integer vs bigint)**
Tables created with `t.references` defaulting to bigint PKs, but some older migrations
used explicit `t.integer` for FK columns instead of `t.references`/bigint:
- match_players.match_id → INTEGER references matches.id BIGINT
- match_players.user_id → INTEGER references users.id BIGINT
- verifications.match_id → INTEGER references matches.id BIGINT
- verifications.winner_user_id → INTEGER references users.id BIGINT
- oracle_transactions.match_id → INTEGER references matches.id BIGINT
- oracle_transactions.verification_id → INTEGER references verifications.id BIGINT
- screenshots.match_id → INTEGER references matches.id BIGINT
- screenshots.user_id → INTEGER references users.id BIGINT
- matches.game_id → INTEGER references games.id BIGINT
- matches.winner_id → INTEGER references users.id BIGINT
Risk: Overflow at 2B rows (unlikely for matches, but correctness issue now).
PostgreSQL will allow the FK but it's bad practice and can cause implicit casts.

**C2 — matches.token_id is nullable**
`add_reference :matches, :token, null: true` — every match must have a token to
calculate wager amounts. The model has `belongs_to :token` (not optional:true checked)
and Match#wager_display / #token_contract_address would silently return nil.
Should be NOT NULL with a default token or require-at-create.

**C3 — No DB-level constraints for status/role/result enum values**
All status/role/result columns use only Rails validations. If values are written
directly via SQL, console, or a bug in a service, invalid values can be persisted.
Affected columns:
- matches.status (8 AASM states)
- match_players.role (creator/challenger)
- match_players.result (win/loss/draw + nil)
- verifications.status (pending/processing/confirmed/rejected/error)
- oracle_transactions.status (pending/signed/submitted/confirmed/failed)
- oracle_transactions.action (settle_winner/refund/flag_dispute)
- screenshots.status (pending + ?)

### HIGH

**H1 — Missing index: match_players.deposited**
Queried constantly:
- Match#both_deposited? → `.where(deposited: true).count`
- Match.open_lobby scope → subquery on MatchPlayer.where(deposited: true)
- ExpireMatchesJob → `.where(deposited: true).exists?`
- MatchesController#confirm_deposit, Canceller, dashboard queries
No index exists. Full scan of match_players on every lobby load.

**H2 — Missing index: match_players.role**
Queried on nearly every match operation:
- Match#creator → find_by(role: "creator")
- Match#challenger → find_by(role: "challenger")
- Match#creator_mp / challenger_mp
- Match.open_lobby subquery: MatchPlayer.where(role: "creator", deposited: true)
- MatchJoinValidator
No index. Combined with deposited, a composite index (role, deposited) would serve
both H1 and H2 for the open_lobby subquery.

**H3 — Missing index: matches.created_at**
Used in:
- Match.open_lobby → ORDER BY created_at DESC
- ExpireMatchesJob → WHERE created_at < 2.hours.ago
- my_matches → ORDER BY created_at DESC
- Dashboard → WHERE created_at >= beginning_of_day / 7.days.ago
- admin/matches → ORDER BY created_at DESC
The status index helps filter but PostgreSQL must then sort the filtered set without
a supporting index. A composite (status, created_at) index would serve the lobby
ORDER BY and the ExpireMatchesJob time-range filter together.

**H4 — open_lobby scope uses a correlated subquery that forces two scans**
```ruby
scope :open_lobby, -> {
  where(status: "waiting")
    .where(id: MatchPlayer.where(role: "creator", deposited: true).select(:match_id))
    .order(created_at: :desc)
}
```
This generates: `WHERE status='waiting' AND id IN (SELECT match_id FROM match_players WHERE role='creator' AND deposited=true)`
The subquery is re-executed for every call. A JOIN or EXISTS subquery plus the
composite index on match_players (role, deposited, match_id) would be faster.

**H5 — Missing index: verifications.status**
Admin dashboard runs multiple `Verification.where(status: ...)` counts and the
admin panel scopes filter by status. No index exists; full table scan each time.

**H6 — Missing index: oracle_transactions.status and oracle_transactions.action**
Admin dashboard queries `OracleTransaction.where(status: ...)` counts. Status column
has no index. Action is also unindexed (queried in admin).

**H7 — Chain.only_one_active_chain is application-level only**
The "only one active chain" business rule is enforced only by a Rails validation.
A concurrent admin action or console update bypasses this. A partial unique index
`WHERE active = true` on chains would enforce it at the DB level.

### MEDIUM

**M1 — matches.metadata uses json, not jsonb**
json stores the raw text and re-parses on every read. jsonb is decomposed binary,
supports GIN indexes, operators (@>, ?, etc.) and is faster for all reads.
Same issue with oracle_transactions.payload.

**M2 — Missing index: screenshots.status**
screenshots.status is unindexed. No evidence of heavy querying yet but consistent
with the rest of the codebase pattern.

**M3 — Missing index: games.active**
`Game.active` (WHERE active=true) is called on almost every controller action and
every page load. With a small games table this is trivial now, but a partial index
WHERE active=true documents intent and is future-proof.

**M4 — Missing index: matches.updated_at**
ExpireMatchesJob queries `WHERE status='pending_deposits' AND updated_at < 30.minutes.ago`.
The status index filters but updated_at has no index for the time range filter.
A composite (status, updated_at) index covers both conditions.

**M5 — users.banned is a nullable boolean**
`banned` has `default: false` but no `null: false` constraint in the schema.
`WHERE banned = false` will exclude NULLs, so `User.active` could miss records
where banned is NULL. The migration should have null: false.

**M6 — users.total_wagered_wei / total_won_wei stored as string**
Storing wei amounts (uint256) as strings forces Ruby-side arithmetic and prevents
SQL aggregations. PostgreSQL NUMERIC can hold arbitrary precision integers up to
~131072 digits before the decimal. This makes treasury calculations (admin/treasury.rb)
require loading all records into Ruby rather than using SQL SUM.

**M7 — verifications.winner_user_id has no conditional NOT NULL**
When status is 'confirmed', winner_user_id should be populated. There is no CHECK
constraint enforcing this. An invalid confirmed verification with no winner is possible.

**M8 — oracle_transactions has no composite index for the settlement query**
OracleSettlementJob does: `match.verifications.order(created_at: :desc).first`
The verifications.match_id index exists but there is no (match_id, created_at)
composite index to serve the ORDER BY without a sort step.

### LOW / MIGRATION SAFETY

**L1 — Migration files missing frozen_string_literal and path comment**
None of the migration files include `# frozen_string_literal: true` or the
`# db/migrate/TIMESTAMP_name.rb` path comment required by project conventions.

**L2 — AddTokenToMatchesAndRemoveCurrency is not safely reversible**
`remove_column :matches, :currency, :string, default: "STRK"` in a `change` method.
Rails can reverse remove_column if type is given, but the default option is lost.
The column removal also did not follow the ignored_columns safety pattern since
this was an early-stage migration.

**L3 — RenameGeminiModelToSourceInVerifications drops multiple columns at once**
20260301115754 drops 5 columns (screenshot_id, nickname_match, fraud_detected,
fraud_reasons, processing_time_ms) in a single migration without the ignored_columns
safety pattern. This is acceptable only if the app was not yet in production.
The fraud_reasons column was declared as jsonb in remove_column but was json in
the original create_table — a type mismatch in the down path.

**L4 — Foreign keys created without on_delete: option on most tables**
- match_players → matches: no on_delete (defaults to RESTRICT)
- match_players → users: no on_delete
- matches → games: no on_delete
- matches → tokens: no on_delete
- screenshots → matches, users: no on_delete
- oracle_transactions → matches, verifications: no on_delete
- verifications → matches, users: no on_delete
Only active_storage and user_game_settings have FKs that are explicit.
Accidental deletes in admin will raise FK violation errors rather than cascading
or nullifying as intended by the model's dependent: options.

**L5 — CreateVerifications migration created a screenshot_id FK that no longer exists**
The original migration added a screenshot_id foreign key and unique index, then
migration 20260301115754 dropped the column. The FK was removed via drop column,
which is fine, but the original migration is now misleading and schema.rb shows
the clean current state.
