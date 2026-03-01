# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

StarkZeal — competitive 1v1 gaming wagering platform on Starknet. Players stake crypto, play a match (Chess.com, Clash Royale, Brawl Stars), the winner is determined via game API verification, and funds are settled through an on-chain escrow contract.

## Commands

```bash
bin/dev                          # Start dev server (Rails + Tailwind + Sass)
bundle exec rspec                # Run all specs
bundle exec rspec spec/models/   # Run specs in a directory
bundle exec rspec spec/models/match_spec.rb        # Run single spec file
bundle exec rspec spec/models/match_spec.rb:15     # Run single example at line
bundle exec rubocop              # Lint (Omakase + performance + rspec + factory_bot)
bundle exec rubocop -A           # Lint + auto-fix
bundle exec brakeman --no-pager  # Security scan
bundle exec bundler-audit        # Gem vulnerability audit
bin/rails db:create db:migrate db:seed  # Setup database
bin/rails credentials:edit       # Edit encrypted credentials
cd contracts/starkzeal && scarb build   # Build Cairo contracts
```

## Architecture

**Stack:** Rails 8.1.2, PostgreSQL, Solid Queue/Cache/Cable, Hotwire (Turbo + Stimulus), Tailwind v4, Slim templates, Importmap (no JS bundler), AASM state machine, JWT auth (wallet-based), Cairo 2.16.0 smart contracts.

### Match Lifecycle (AASM in `app/models/match.rb`)

```
waiting → pending_deposits → matched → pending_verification → verified → settled
                                ↓              ↓
                             forfeit ──────→ verified → settled
                                               ↓
                                            disputed
waiting/pending_deposits/disputed → cancelled
```

Key events: `join_match`, `confirm_funded`, `submit_result`, `verify`, `settle`, `forfeit`, `cancel`

### Request Flow

- **Auth:** `POST /auth/nonce` → wallet signs → `POST /auth/verify` → JWT issued. Controllers use `JwtAuthenticatable` concern with `authenticate_user_from_token!` before_action.
- **Match creation:** Controller → `Matches::Creator` service → `ConfirmDepositJob` (polls Starknet RPC) → `confirm_funded!` → `AutoVerifyMatchJob` (queries game API after 5min) → `OracleSettlementJob` (settles escrow on-chain)
- **Surrender:** `POST /matches/:id/surrender` → sets winner, creates Verification, `forfeit!` → `OracleSettlementJob`

### Service Layer (`app/services/`)

All business logic lives in service objects, not controllers:
- `auth/` — NonceGenerator, SignatureVerifier (MVP: format-only), TokenIssuer, TokenDecoder
- `matches/` — Creator, Joiner, Canceller
- `game_api/` — BaseVerifier → ChessComVerifier, SupercellVerifier; PlayerLookup (validates in-game names)
- `oracle/` — Signer (MVP: SHA256, not real Starknet signing), PayloadBuilder
- `trust/` — ScoreCalculator (adjusts user trust_score per event)

### Validators (`app/validators/`)

Custom composable validators (not ActiveRecord validations): `BaseValidator` with `Rules::Presence`, `Rules::Numericality`, `Rules::Custom`. `validate!` raises `BaseValidator::ValidationError` (rescued globally in ApplicationController).

### Serializers (`app/serializers/`)

Custom `BaseSerializer` with `as_json` and `self.many(collection)`. All JSON responses use serializers — never `render json: @model`.

### Turbo Streams (Real-time)

- Lobby: `turbo_stream_from "lobby"` / `"lobby_game_#{slug}"` — `LobbyBroadcastable` concern on Match (prepend new, remove joined/cancelled)
- Match detail: `turbo_stream_from "match_#{id}"` — broadcasts from jobs/services via `broadcast_replace_to`

### API Clients (`lib/api_clients/`)

HTTP clients (Faraday): `ChessCom`, `Supercell`, `CoinGecko`, `StarknetRpc`. Game providers are DB-backed (`Provider` model with encrypted `api_key`), configurable from admin panel.

### Smart Contract (`contracts/starkzeal/src/wager.cairo`)

Cairo escrow: `deposit(match_id, token, amount)`, `settle(match_id, winner)`, `refund(match_id)`. Deployed on Starknet Sepolia.

## Conventions

- `# frozen_string_literal: true` on every Ruby file
- Slim templates (not ERB)
- Service objects for all business logic; jobs enqueued from services, not controllers
- Rubocop: Omakase base, LineLength 150, MethodLength 25
- `.slim` files excluded from rubocop (false syntax errors)
- `dom_id(match)` on all Turbo Stream targets
- Frontend auth: JWT in `localStorage` as `starkzeal_token`, address as `starkzeal_address`
- Models have `# == Schema Information` comments at the top
