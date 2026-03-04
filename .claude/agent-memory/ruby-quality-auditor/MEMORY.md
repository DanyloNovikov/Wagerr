# Ruby Quality Auditor - Memory

See `patterns.md` for full architectural notes.

## Key Security Findings (First Audit, 2026-03-04)

- **CRITICAL: Auth bypass** — `Auth::SignatureVerifier` does NOT verify Starknet ECDSA signatures. It only checks the signature array is non-empty. Anyone knowing an address can auth by sending `["a","b"]`. Tracked in `app/services/auth/signature_verifier.rb`.
- **HIGH: Command injection surface** — `Starknet::ContractReader`, `Starknet::TokenTransfer`, `Starknet::TransactionSender` pass DB-sourced values (`contract_address`, `winner_address`, `rpc_url`) as shell args via `Open3.capture3`. Brakeman flags all three.
- **HIGH: Missing HTTPS enforcement** — `config.force_ssl` and `config.assume_ssl` are commented out in `config/environments/production.rb`.
- **HIGH: CSP disabled** — entire `config/initializers/content_security_policy.rb` is commented out.
- **HIGH: Unbounded pagination** — `params[:per_page]` and `params[:offset]` in `MatchesController#my_matches` have no upper bound; a client can request any limit/offset.
- **MEDIUM: BigDecimal(user_input) without rescue** — `app/admin/treasury.rb:16` calls `BigDecimal(amount)` on a raw string; raises `ArgumentError` on malformed input.
- **MEDIUM: html_safe on DB data** — `app/admin/providers.rb:34` calls `.html_safe` on `link_to(...).join(", ")`. Game names come from DB.
- **MEDIUM: Starknet address not validated at auth time** — `Auth::NonceGenerator` accepts any string as `starknet_address`. Validation only happens on `User` model save, but `find_or_initialize_by` could silently fail.
- **LOW: `signature` param not filtered from logs** — `params[:signature]` is sent to `AuthController#verify` and could contain wallet key material.

## Architecture Patterns

- Service objects: `app/services/` — all business logic; jobs enqueued from services, never controllers.
- Validators: `app/validators/` — composable, raise `BaseValidator::ValidationError` caught in `ApplicationController`.
- Serializers: `app/serializers/` — custom `BaseSerializer`, never `render json: @model`.
- JWT auth: `JwtAuthenticatable` concern, `HS256`, `secret_key_base`.
- AASM state machine on `Match` — states: waiting, pending_deposits, matched, pending_verification, verified, settled, disputed, cancelled.
- Starknet CLI wrapper: `Open3.capture3` with starkli binary (not an SDK).
- Provider API keys encrypted via ActiveRecord encryption (`encrypts :api_key`).

## RuboCop Status

- Zero offenses on first full run (rubocop 1.85.0 with omakase + performance + rspec + factory_bot).
- Plugin migration warnings for rubocop-performance, rubocop-rspec, rubocop-factory_bot (should use `plugins:` key instead of `require:`).

## Brakeman Status

- 3 HIGH confidence Command Injection warnings: contract_reader.rb:50, token_transfer.rb:38, transaction_sender.rb:48.
- No SQL injection, XSS, mass assignment, or redirect warnings flagged.

## Bundler Audit

- No vulnerabilities found as of 2026-03-04.

## Tournaments Feature Audit (2026-03-04)

- **MEDIUM: Race condition in Registrar** — `@tournament.reload.full?` is called outside the lock after the transaction commits. Multiple concurrent registrations can all see `full? == true` and each enqueue `LockTournamentJob`. The job is idempotent (checks `full?` and `registration?` before acting) so this is safe, but wasteful. The `full?` check should use the locked tournament object inside the transaction.
- **MEDIUM: `generate_unique_invite_code` cross-table uniqueness check** — `Tournament.generate_unique_invite_code` also checks `Match.exists?(invite_code: code)`. This is a cross-table uniqueness guarantee; it is not enforced at the DB level. The DB unique index on `tournaments.invite_code` is table-scoped only. Acceptable for MVP but the cross-table check is untested logic.
- **MEDIUM: `total_rounds` set on creation but not recomputed** — `Creator` calculates `total_rounds` as `Math.log2(max_participants).to_i` using the declared max. `BracketGenerator` recalculates from the actual number of participants using `next_power_of_2`. If a tournament is created for 16 but only 10 register before locking, the stored `total_rounds` (4) disagrees with the actual bracket rounds (4 — padded to 16, so same result here, but the two values come from different sources and could diverge under non-power-of-2 participant counts if ALLOWED_SIZES constraints are ever relaxed).
- **MEDIUM: `next_power_of_2(0)` returns 0** — `0 & -1 == 0` evaluates true, returning 0. If a tournament somehow starts bracket generation with 0 participants, `Math.log2(0)` raises `Math::DomainError`. Defensive guard needed.
- **LOW: Duplicate invite code generation logic** — `Tournament.generate_unique_invite_code` is a near-copy of `Match.generate_unique_invite_code`. Should be extracted to a shared module (e.g., `Concerns::InviteCodeGeneratable`).
- **LOW: `cancel` AASM after callback sets `completed_at`** — semantically wrong: `completed_at` should record when a tournament completes, not when it is cancelled. Should use a dedicated `cancelled_at` column.
- **LOW: `|| false` redundant on Boolean cast** — `TournamentsController#create` line 83: same pattern seen in previous private-matches audit. `ActiveModel::Type::Boolean.new.cast(params[:private])` already returns nil/false for falsey input; `|| false` is noise.
- **LOW: `TournamentSerializer#viewer_is_participant?` iterates loaded association in Ruby** — calls `@record.tournament_participants.any? { |tp| tp.user_id == @viewer.id }`. If the association is not loaded this fires a query per serializer call. Should use `@record.tournament_participants.loaded? ? ... : exists?`.
- **LOW: `TournamentMatch#fill_player_slot!` raises bare RuntimeError** — should raise a named error class (e.g., `TournamentMatch::SlotFullError < StandardError`) consistent with the rest of the codebase using specific error classes.
- **LOW: `BracketGenerator#call` seeds participants in a separate loop before the main transaction** — the `each_with_index { p.update!(seed:) }` loop runs outside the transaction block, so seed assignment is not rolled back if bracket creation fails.
- **LOW: `TournamentMatchSerializer#serialize_participant` triggers N+1 on `participant.user`** — each TournamentMatch serialization calls `participant.user.id` and `.display_name`. If `tournament_matches` are not eager-loaded with `player1_participant: :user` etc., this is an N+1. The `show` action does eager-load but `as_json_with_bracket` does not guard against unloaded associations.
- **LOW: `AdvancementEngine#complete_tournament!` fires `:clean_match` trust event for the winner only** — no trust event is fired for any loser or other participants. Inconsistent with match-level trust scoring. Intentional or oversight?
- **PATTERN: `LockTournamentJob` is idempotent** — guards with `return unless tournament.registration?` and `return unless tournament.full?`. Safe for re-enqueue from multiple concurrent Registrar calls.
- **PATTERN: `AdvancementEngine` uses `with_lock` double-checked locking** — correct pattern, consistent with how other services handle concurrency.
- **RUBOCOP: 8 `Layout/SpaceInsideArrayLiteralBrackets` offenses in `bracket_generator.rb`** — all auto-corrected with `rubocop -A`. No remaining offenses in tournament files.
- **BRAKEMAN: No new warnings** — tournament code adds 0 new Brakeman findings.

## Private Matches Feature Audit (2026-03-04)

- **MEDIUM: invite_code brute-force enumeration** — `show_by_invite` originally did `find_by!(invite_code:)` without scoping to `private: true`. A public match with a leaked invite code slug would have been discoverable. Fixed by adding `private: true` to the finder condition.
- **LOW: `invite_path` returned a hard-coded string** — `"/invite/#{invite_code}"` bypasses the router; path helpers should be used. Fixed to use `Rails.application.routes.url_helpers.match_invite_path`.
- **LOW: `|| false` on Boolean cast is redundant** — `ActiveModel::Type::Boolean.new.cast(nil)` already returns `nil` (falsey); the `|| false` coercion was harmless but noisy. Removed.
- **LOW: `generate_invite_code!` used `unless` inside a loop** — `next if` is the idiomatic Ruby form for loop guard clauses. Refactored.
- **PATTERN: `generate_invite_code!` is called inside the transaction in `Matches::Creator`** — correct placement; ensures invite code is always set before the transaction commits or rolls back atomically.
- **PATTERN: `private` column name** — `private` is a Ruby reserved keyword on Object; AR generates `private?` predicate correctly but the column name is not intrinsically dangerous in Rails. No change needed.
- **DB: partial unique index on `invite_code`** — `WHERE invite_code IS NOT NULL` is correct and efficient; NULL rows don't compete.
- **Serializer: `invite_code` exposed to all callers** — `MatchSerializer` returns `invite_code` unconditionally. For opponents who haven't joined yet this is fine (they need it to join); post-match the code is inert. Acceptable risk, monitor if feature expands.
