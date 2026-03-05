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

## Supercell/AutoVerify Audit (2026-03-05)

- **MEDIUM: `submit_result!` called without guard in `AutoVerifyMatchJob#perform`** — `match.submit_result!` is called if `match.matched?` but no `with_lock` is used. Concurrent job executions (e.g., duplicate enqueue) can both observe `matched?` and both call `submit_result!`; the second raises `AASM::InvalidTransition`. Should use `with_lock` before the state transition.
- **MEDIUM: `handle_winner` does case-insensitive name match on `in_game_name` without normalizing Supercell `#` prefix** — `p.in_game_name&.downcase == winner_name&.downcase` works for Chess.com but for Supercell, `winner_name` comes from the API as `#ABC123` and `in_game_name` may or may not have the `#`. Match can fail causing a spurious dispute.
- **MEDIUM: `create_verification` called outside the winner-setting transaction** — `create_verification`, `mp.update!(result: "win")`, `match.update!(winner:)`, and `match.verify!` are separate DB calls with no wrapping transaction. A crash between any two leaves the match in a corrupt state.
- **MEDIUM: `ApiClients::Base#build_connection` `retry_block` uses `sleep` inside a Faraday middleware lambda** — `sleep` inside a Solid Queue worker thread blocks the thread. For high concurrency this is acceptable only if rate-limit headers are actually present (which they rarely are); the unconditional `sleep` cap of 10s is the only guard. Document this as an accepted trade-off. The bigger concern: `sleep_secs = retry_after.to_f / 1_000_000` — if `x-ratelimit-retry-after` is in *seconds* rather than microseconds (Supercell docs are ambiguous per game), this produces an effectively zero sleep and wastes retries.
- **LOW: `GameApi::SupercellVerifier#verify` does not rescue `ApiClients::Supercell::ApiError`** — `fetch_battlelog` re-raises it as `VerificationError`, but `verify` only rescues `Faraday::Error`. If the Supercell client raises `ApiError` for any other reason (non-HTTP path), it propagates uncaught to the job, which then retries as `Faraday::Error` — but `ApiError < StandardError`, not `Faraday::Error`, so it won't match the job's `retry_on` clause and the job will fail permanently.
- **LOW: `find_matching_battle` skips battles with unparseable `battleTime`** — `parse_battle_time` returns `nil` on `ArgumentError`; the `next false if battle_time && battle_time < cutoff` guard treats `nil` as "no time filter", so corrupted/missing timestamps allow old battles through. Should default to rejecting unparseable timestamps.
- **LOW: `PlayerLookup` instantiates a new HTTP client on every `chess_com_client` / `supercell_client` call** — the memoization (`@connection ||=`) is on the Faraday connection object inside the client, but the client object itself is rebuilt on every method call. With the retry middleware this is harmless, but it reads as a bug; use `@chess_com_client ||=` and `@supercell_client ||=` in `PlayerLookup`.
- **LOW: `handle_error` hard-codes `attempt < 5` but `handle_not_found` hard-codes `attempt < max_attempts` (10)** — two different retry budgets with no named constant. Magic numbers; should use `MAX_ERROR_ATTEMPTS = 5` and `MAX_NOT_FOUND_ATTEMPTS = 10` constants.
- **LOW: `broadcast_update` rescues bare `=> e`** — `rescue => e` catches all `StandardError` descendants including `OOM`, `NoMethodError`, etc. Should rescue `ActionView::Template::Error, ActionController::RoutingError` or at minimum log the class as well as the message.
- **LOW: `ApiClients::Supercell#player_path` double-encodes the `#`** — `delete_prefix("#")` strips the `#`, then encodes the remainder, then prepends `%23` (hard-coded). This is correct and intentional but the comment is missing; a future reader may think `delete_prefix` + `URI.encode_uri_component` is sufficient and remove the `%23` prefix.
- **PATTERN: `ApiClients::Base` is a pure mixin (no instance state)** — `build_connection` is private, clients hold their own `@connection`. Clean separation.
- **PATTERN: `GameApi::SupercellVerifier` is stateless between calls** — all data flows through `verify` return value, no side effects in the verifier itself. Good.
- **PATTERN: `AutoVerifyMatchJob` implements its own retry loop on top of Solid Queue retries** — the manual `attempt:` parameter handles `STATUS_NOT_FOUND` (poll for up to 30 min) and `STATUS_ERROR` (up to 5 attempts), while Solid Queue `retry_on` handles `Faraday::TooManyRequestsError` and transient network errors. Layered correctly.
- **RUBOCOP: Zero offenses across all five files.**
- **BRAKEMAN: No new warnings from these files.** Existing 3 HIGH warnings unchanged (starknet CLI wrappers).

## Lib Helpers Refactor Audit (2026-03-05)

### Fixes Applied
- **`TokenAmountFormatter` — Float precision bug fixed**: Rewrote to use `BigDecimal` instead of `Float`. `amount.to_f / 10**18` silently loses precision for amounts > ~10^15 wei. Fixed with `amount_wei.to_s.to_d / BigDecimal(10)**decimals`. Added `require "bigdecimal"` + `require "bigdecimal/util"`.
- **`Starknet::U256.parse` — permissive empty-array handling fixed**: Was `return 0 if felts.empty?`. Now raises `ArgumentError` — callers must not pass empty arrays. Also added hex-prefix validation so decimal strings fail loudly.
- **`Starknet::U256.from_integer` — added negative value guard**: Was silently computing wrong values for negative input.
- **`Starknet::Validations#valid_felt?` — removed ActiveSupport dependency**: Replaced `value.present?` with `!value.empty?` (works with pure Ruby).
- **`GameDefaultUpdater#call` — silent save failure fixed**: `.update(...)` return value was ignored. Now logs a warning on failure.
- **`TournamentMath` — documented edge cases**: `next_power_of_2(0)` returns 1 (not 0; the `<= 1` guard fires). Added docstring.
- **`BracketGenerator#call` — empty participant guard added**: Raises `ArgumentError` if `participants.empty?` before calling `Math.log2`.
- **`ConfirmDepositJob#check_both_deposited` — race condition fixed**: `confirm_funded!` now called inside `with_lock` with double-checked state. `AutoVerifyMatchJob` only enqueued if transition actually happened.
- **`OracleSettlementJob` — `retry_on` order fixed**: More-specific `TransactionError` must be declared before `StandardError`; otherwise the general handler always wins and the specific retry policy is never applied.
- **`AutoVerifyMatchJob` — unknown status branch added**: Added `else` clause logging an error for unexpected verifier statuses.
- **`ChessComVerifier#determine_result` — speculative `loser_username` assignment eliminated**: Moved loser assignment inside the `winner_username` present branch. Also fixed nil-safe `winner_username&.downcase` → `winner_username.downcase` (always present at that point).
- **`PlayerLookup` — client memoization added**: `@chess_com_client ||=` and `@supercell_client ||=` prevent rebuilding Faraday connections on each call.
- **`MatchesController#broadcast_match_update` — dead wrapper removed**: One-liner private method was pure indirection; replaced with direct `@match.broadcast_match_content`.
- **Style: Trailing blank `private` section in `Matches::Joiner` removed.**

### Patterns Confirmed
- `retry_on` ordering matters in ActiveJob: declare specific exceptions before general ones.
- `with_lock` double-checked locking is the correct pattern for all AASM state transitions called from concurrent jobs.
- `BigDecimal` must be used for token wei amounts — Float is lossy above ~10^15 wei (common with 18-decimal tokens).
- `lib/` helpers using `module_function` should avoid ActiveSupport methods (`present?`) to keep them pure-Ruby compatible.

## Support Feature Audit (2026-03-05)

- **MEDIUM: `MessageCreator#call` — `start!` and `create!` not in transaction**: If `create!` raised, `start!` was already committed. Fixed by wrapping both in `ActiveRecord::Base.transaction`.
- **MEDIUM: `MessageCreator` did not guard closed/resolved tickets**: Service had no `accepting_messages?` check. Admin HTTP form path could write to closed tickets. Fixed by raising `Support::MessageCreator::TicketClosedError` at entry. All callers (channel, admin form) now rescue it.
- **MEDIUM: Rate-limit in `SupportTicketChannel` was non-atomic**: `read` then `write` allowed two concurrent frames to both read `count=0` and both write `1`. Fixed with `write(unless_exist:) + increment` pattern (atomic in Solid Cache).
- **MEDIUM: `TicketCreationValidator` did not validate `initial_body`**: Blank body passed DB constraint check and raised `ActiveRecord::StatementInvalid` instead of a clean `ValidationError`. Fixed by adding `Rules::Presence` and `Rules::Length` for `initial_body`. `TicketCreator` updated to pass `initial_body:` to validator.
- **MEDIUM: match_id validator did not scope to owner**: Any user could reference any match ID. Fixed to join `match_players` and check `user_id: p[:user].id`.
- **LOW: `set_ticket` in controller used fragile `params[:id] || active.first&.id`**: `find(nil)` raises a confusing 404 when no active ticket exists. Fixed with `pick(:id)` and `presence` check.
- **LOW: AASM transitions in controller not rescued**: `close!` / `reopen!` raised `AASM::InvalidTransition` on concurrent double-submit. Fixed with per-action rescue rendering 422.
- **LOW: Admin member actions broadcast hardcoded status strings**: `"resolved"`, `"closed"`, `"open"` literals — not `resource.status` after transition. Fixed to use `resource.status`. Added `AASM::InvalidTransition` rescue with redirect + alert.
- **LOW: Admin `reply` action did not rescue `TicketClosedError`**: Could write to closed tickets from the admin HTTP form. Fixed.
- **LOW: `TicketSummarySerializer` fired 2 extra queries per record**: `messages.order(:created_at).last` always queried even when association was loaded by `for_admin` scope. Fixed with `association(:messages).loaded?` guard using `max_by(&:created_at)`.
- **LOW: `TicketSerializer` fired extra query on messages**: `messages.order(:created_at)` always issued. Fixed with same `loaded?` guard using `sort_by`.
- **RUBOCOP: Zero offenses across all 13 files before and after fixes.**
- **BRAKEMAN: No new warnings from support feature.**

### Support Feature Patterns
- `Support::Ticket` uses `one active per user` DB partial unique index — correct enforcement at DB level.
- `before_update { raise ActiveRecord::ReadOnlyRecord }` on `Support::Message` — immutable message pattern; correct.
- `SupportAdminChannel#reply` double-checks `current_admin_user` inside action — semantically redundant (subscribed already rejects non-admins) but harmless defensive guard.
- `ApplicationCable::Connection` supports both JWT users and Warden admin users on same connection — `identified_by :current_user, :current_admin_user`.

## Private Matches Feature Audit (2026-03-04)

- **MEDIUM: invite_code brute-force enumeration** — `show_by_invite` originally did `find_by!(invite_code:)` without scoping to `private: true`. A public match with a leaked invite code slug would have been discoverable. Fixed by adding `private: true` to the finder condition.
- **LOW: `invite_path` returned a hard-coded string** — `"/invite/#{invite_code}"` bypasses the router; path helpers should be used. Fixed to use `Rails.application.routes.url_helpers.match_invite_path`.
- **LOW: `|| false` on Boolean cast is redundant** — `ActiveModel::Type::Boolean.new.cast(nil)` already returns `nil` (falsey); the `|| false` coercion was harmless but noisy. Removed.
- **LOW: `generate_invite_code!` used `unless` inside a loop** — `next if` is the idiomatic Ruby form for loop guard clauses. Refactored.
- **PATTERN: `generate_invite_code!` is called inside the transaction in `Matches::Creator`** — correct placement; ensures invite code is always set before the transaction commits or rolls back atomically.
- **PATTERN: `private` column name** — `private` is a Ruby reserved keyword on Object; AR generates `private?` predicate correctly but the column name is not intrinsically dangerous in Rails. No change needed.
- **DB: partial unique index on `invite_code`** — `WHERE invite_code IS NOT NULL` is correct and efficient; NULL rows don't compete.
- **Serializer: `invite_code` exposed to all callers** — `MatchSerializer` returns `invite_code` unconditionally. For opponents who haven't joined yet this is fine (they need it to join); post-match the code is inert. Acceptable risk, monitor if feature expands.
