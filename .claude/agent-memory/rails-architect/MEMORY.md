# Rails Architect Memory — StarkZeal

## Codebase Status (as of 2026-03-04)
Single initial commit. Clean slate beyond core match lifecycle.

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

## Known Architectural Issues
- `surrender` action in MatchesController has business logic (Verification.create!, trust score, job enqueue) directly in controller — should be a Matches::Surrenderer service

## Detailed Notes
- See `patterns.md` for service/validator/serializer patterns
- See `tournament-design.md` for tournament architecture decisions
