# Rails Architect Memory — StarkZeal

## Codebase Status (as of 2026-03-05)
Active development. Helper module extraction refactoring completed (reviewed 2026-03-05).

## Key Patterns (verified against source)
- Service objects: `ServiceClass.new(...).call` pattern, no `Result` wrapper — raise on failure
- Validators: `BaseValidator` subclasses with `rules` method; raise `BaseValidator::ValidationError` (hash of field errors); rescued in ApplicationController
- Serializers: `BaseSerializer` with `as_json` and `self.many`; NEVER `render json: @model`
- Controllers: `before_action :authenticate_user_from_token!` from `JwtAuthenticatable`; JSON actions skip forgery protection
- Jobs: enqueued from services or other jobs, NEVER from controllers (surrender action in MatchesController is a VIOLATION — business logic leaking into controller, worth flagging)
- AASM: `aasm column: :status`, events use `after` blocks for timestamp updates
- Broadcasts: `broadcast_replace_to("match_#{id}", target: "match_content", partial: "matches/match_content")`
- Turbo lobby: `LobbyBroadcastable` concern on Match model
- Trust: `Trust::ScoreCalculator.new(user:, event:).call` — adjusts trust_score, auto-bans < 10.0

## Domain Model (confirmed schema)
- `matches`: status(string), wager_amount_wei(string), contract_match_id, invite_code, private, game_id, token_id, winner_id
- `match_players`: role(creator/challenger), deposited, deposit_tx_hash, in_game_name, result(win/loss/draw), profile_data(jsonb)
- `users`: trust_score(decimal 5,2), banned, matches_won/lost/drawn, total_wagered_wei, total_won_wei
- `oracle_transactions`: action(settle_winner/refund/flag_dispute), status(pending/signed/submitted/confirmed/failed)
- Private matches: invite_code (8 char A-Z0-9), check constraint enforces format, unique partial index

## Job Topology
- `ConfirmDepositJob` — polls Starknet RPC for tx finality; on both_deposited -> confirm_funded! -> enqueues AutoVerifyMatchJob(wait: 5min)
- `AutoVerifyMatchJob` — queries game API; on winner -> verify! -> enqueues OracleSettlementJob; retries with attempt counter
- `OracleSettlementJob` — calls wager.cairo settle(); match.settle!
- `OracleRefundJob` — calls wager.cairo refund()
- `ExpireMatchesJob` — cancels stale waiting (>2h) and stalled deposit (>30min) matches

## Match Lifecycle AASM
waiting -> pending_deposits -> matched -> pending_verification -> verified -> settled
Branches: forfeit (matched/pending_verification -> verified), dispute (pending_verification -> disputed -> verified), cancel (waiting/pending_deposits/disputed -> cancelled)

## Known Architectural Issues (updated 2026-03-13 comprehensive review)
- `surrender` action in MatchesController has business logic (Verification.create!, trust score, job enqueue) directly in controller — should be a Matches::Surrenderer service [BLOCKER]
- `Auth::SignatureVerifier` raises NotImplementedError in production — no real Starknet sig verification wired up [BLOCKER]
- `Open3.capture3` starkli invocations in TransactionSender/ContractReader/TokenTransfer are host-filesystem-dependent (paths hardcoded to ~/.starkli/); single-server only [HIGH]
- All 4 Solid Queue DB connections share same DATABASE_URL — no isolation, fine at current scale [HIGH]
- `Chain.current` queries DB on every call with no caching — fires on every match page load, every job init [HIGH; fix: Rails.cache.fetch("chain:current", 5.min)]
- `AutoVerifyMatchJob` has dead `retry_on Faraday::Error` declarations — verifiers catch errors internally, exception never surfaces to retry mechanism [MEDIUM]
- `OracleRefundJob` does not cancel! a disputed match after refund — match stays in :disputed state forever [MEDIUM]
- `ConfirmDepositJob` uses broad `retry_on StandardError` — bad tx hashes or programming errors retry 10 times over hours [MEDIUM]
- `Match#metadata.dig("tournament_match_id")` magic field — should be nullable FK `tournament_match_id` on matches table [MEDIUM]
- `BaseSerializer.self.many` does not forward kwargs — `MatchSerializer.many(matches)` silently drops viewer: [MEDIUM]
- CSP is report-only in production — not enforced [MEDIUM]
- `broadcast_match_content` in MatchesController#broadcast_match_update is fine; it delegates to match.broadcast_match_content (not a violation)
- Trust score update paths are not unified — surrender/auto-verify/tournament-complete each call ScoreCalculator separately with different coverage
- `OracleSettlementJob` failure exhaustion leaves match in :verified with no funds-settled — no admin alert, no recovery path documented

## Lib Helper Modules (verified 2026-03-05)
- `lib/starknet/constants.rb` — regex + path constants; referenced by models, services
- `lib/starknet/validations.rb` — module_function; validate_address!/validate_url! accept error_class: kwarg (correct pattern)
- `lib/starknet/u256.rb` — parse/from_integer; used by ContractReader and TokenTransfer
- `lib/token_amount_formatter.rb` — module_function; used by Match#wager_display, Tournament#entry_fee_display
- `lib/invite_code_generator.rb` — module_function; CODE_FORMAT constant used by controllers for validation
- `lib/chess_com_username.rb` — module_function; normalize only
- `lib/jwt_secret.rb` — module_function; thin wrapper over secret_key_base (fine, single source of truth)
- `lib/tournament_math.rb` — module_function; next_power_of_2 for bracket sizing
- `lib/game_default_updater.rb` — module_function but has ActiveRecord side-effects — naming is misleading
- `lib/supercell_tag.rb` — module_function; normalize + url_encode
- autoload: config.autoload_lib(ignore: %w[assets tasks]) covers all of lib/ — no manual require needed
- FIXED: StarknetAddressable was duplicating STARKNET_ADDRESS_RE locally; now uses Starknet::Constants::STARKNET_ADDRESS_RE

## Scalability Notes
- Job queue separation needed at 10x: oracle on `critical`, game_api on `default`, broadcasts on `low` (queue.yml not yet configured)
- `AutoVerifyMatchJob` attempt counter lives in method arg — resets on process restart; consider persisting in match.metadata
- `TournamentBroadcastable#broadcast_bracket_update` does full Tournament.includes reload on every match result — will be expensive at 32-player tournaments
- `UsersController#upsert_game_defaults` has inline AR operations in controller — migrate to Users::GameSettingsUpdater service when logic grows

## Pre-Launch Blocklist
1. Implement real Starknet signature verification
2. Extract Matches::Surrenderer service
3. Bake starkli into Docker image, make paths env-configurable
4. Set CSP report_only = false
5. Fix config.action_mailer.default_url_options host (still "example.com")

## Detailed Notes
- See `patterns.md` for service/validator/serializer patterns
- See `tournament-design.md` for tournament architecture decisions
