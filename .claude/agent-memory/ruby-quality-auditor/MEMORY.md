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

## Private Matches Feature Audit (2026-03-04)

- **MEDIUM: invite_code brute-force enumeration** — `show_by_invite` originally did `find_by!(invite_code:)` without scoping to `private: true`. A public match with a leaked invite code slug would have been discoverable. Fixed by adding `private: true` to the finder condition.
- **LOW: `invite_path` returned a hard-coded string** — `"/invite/#{invite_code}"` bypasses the router; path helpers should be used. Fixed to use `Rails.application.routes.url_helpers.match_invite_path`.
- **LOW: `|| false` on Boolean cast is redundant** — `ActiveModel::Type::Boolean.new.cast(nil)` already returns `nil` (falsey); the `|| false` coercion was harmless but noisy. Removed.
- **LOW: `generate_invite_code!` used `unless` inside a loop** — `next if` is the idiomatic Ruby form for loop guard clauses. Refactored.
- **PATTERN: `generate_invite_code!` is called inside the transaction in `Matches::Creator`** — correct placement; ensures invite code is always set before the transaction commits or rolls back atomically.
- **PATTERN: `private` column name** — `private` is a Ruby reserved keyword on Object; AR generates `private?` predicate correctly but the column name is not intrinsically dangerous in Rails. No change needed.
- **DB: partial unique index on `invite_code`** — `WHERE invite_code IS NOT NULL` is correct and efficient; NULL rows don't compete.
- **Serializer: `invite_code` exposed to all callers** — `MatchSerializer` returns `invite_code` unconditionally. For opponents who haven't joined yet this is fine (they need it to join); post-match the code is inert. Acceptable risk, monitor if feature expands.
