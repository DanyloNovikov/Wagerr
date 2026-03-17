# StarkZeal

Competitive 1v1 gaming wagering platform on Starknet. Players stake crypto, play a match, the winner is determined via game API verification, and funds are settled through an on-chain escrow contract.

**Live on Starknet Sepolia** | Rails 8.1 | Cairo 2.16 | Hotwire | Tailwind v4

---

## How It Works

```
Player A creates match (100 STRK)
    |
    v
Player A deposits 100 STRK to Escrow contract
    |
    v
Player B joins + deposits 100 STRK
    |
    v
Both play a game (Chess.com / Clash Royale / Brawl Stars)
    |
    v
Backend verifies result via game API
    |
    +--> Winner found --> Oracle calls settle()
    |                         Winner gets 193 STRK
    |                         Treasury gets 7 STRK (3.5%)
    |
    +--> Draw ----------> Oracle calls settle_draw()
    |                         Each player gets 96.5 STRK
    |                         Treasury gets 7 STRK (3.5%)
    |
    +--> Cancelled ------> Oracle calls refund()
                              Each player gets 100 STRK back
```

---

## Architecture

```
Browser (Stimulus + Turbo)
    |
    |-- Wallet (Braavos / ArgentX)
    |       |
    |       +-- Signs auth message --> JWT issued
    |       +-- Signs deposit tx ----> Escrow contract
    |
    +-- HTTP/WS --> Rails 8 (Puma)
                        |
                        +-- PostgreSQL (primary + Solid Cache/Queue/Cable)
                        |
                        +-- Solid Queue jobs
                        |       |
                        |       +-- ConfirmDepositJob (polls Starknet RPC)
                        |       +-- AutoVerifyMatchJob (queries game APIs)
                        |       +-- OracleSettlementJob (calls settle on-chain)
                        |       +-- OracleRefundJob (calls refund on-chain)
                        |       +-- OracleDrawSettlementJob (calls settle_draw)
                        |
                        +-- Turbo Streams (real-time lobby + match updates)
                        |
                        +-- starkli CLI --> Starknet RPC
                                                |
                                                +-- Escrow Contract (Cairo)
                                                        |
                                                        +-- STRK token (ERC20)
```

---

## Stack

| Layer | Technology |
|-------|-----------|
| **Backend** | Ruby 3.4, Rails 8.1, PostgreSQL 16 |
| **Frontend** | Hotwire (Turbo + Stimulus), Tailwind v4, Slim templates, Importmap |
| **Smart Contract** | Cairo 2.16, OpenZeppelin (Ownable, Pausable, Upgradeable) |
| **Blockchain** | Starknet Sepolia, STRK token |
| **Auth** | Wallet-based (Braavos/ArgentX) + JWT |
| **Jobs** | Solid Queue (database-backed) |
| **Cache** | Solid Cache (database-backed) |
| **WebSocket** | Solid Cable (database-backed) |
| **Deployment** | Kamal, Docker, Thruster |
| **Monitoring** | Sentry (errors + performance) |
| **Admin** | ActiveAdmin + CanCanCan RBAC |

---

## Match Lifecycle

```
waiting --> pending_deposits --> matched --> pending_verification --> verified --> settled
                                    |               |
                                 forfeit ---------> verified --> settled
                                                    |
                                                 disputed
waiting / pending_deposits / disputed --> cancelled
```

| Event | Trigger | What happens |
|-------|---------|-------------|
| `join_match` | Challenger joins | State: waiting -> pending_deposits |
| `confirm_funded` | Both deposited on-chain | State: pending_deposits -> matched |
| `submit_result` | 5 min after matched | State: matched -> pending_verification |
| `verify` | Game API confirms winner | State: pending_verification -> verified |
| `settle` | Oracle settles on-chain | State: verified -> settled |
| `forfeit` | Player surrenders | State: matched -> verified (skip API) |
| `dispute` | API fails or mismatch | State: pending_verification -> disputed |
| `cancel` | Creator cancels | Refunds deposits |

---

## Smart Contract (Escrow v2.0.0)

Trustless on-chain escrow holding player wagers until settlement.

### Roles

| Role | Can do |
|------|--------|
| **Player** | `deposit()` — stake wager |
| **Oracle** (backend) | `settle()`, `settle_draw()`, `refund()` — resolve matches |
| **Owner** (admin) | `pause()`, `set_oracle()`, `set_commission_bps()`, `upgrade()`, `emergency_refund()` |

### Money Flow

```
                deposit()                    settle()
Player A ---- 100 STRK ---->+----------+---- 193 STRK ----> Winner
                             |  ESCROW  |
Player B ---- 100 STRK ---->|  (200)   |----   7 STRK ----> Treasury
                             +----------+
                                  |
                              refund()
                            100 STRK ----> Player A
                            100 STRK ----> Player B
```

### Security

- Checks-Effects-Interactions (CEI) pattern in all functions
- `settle()` requires `deposit_count == 2` (both players funded)
- `renounce_ownership()` disabled (OwnableImpl, not MixinImpl)
- Duplicate address detection in refund
- Zero-address checks on winner, treasury, oracle, class_hash
- MAX_COMMISSION_BPS = 2000 (20% cap)
- Token whitelist prevents fake-token attacks
- Pausable deposits for emergencies
- `emergency_refund()` bypasses oracle if key is lost

See [`contracts/starkzeal/ESCROW_FLOW.md`](contracts/starkzeal/ESCROW_FLOW.md) for detailed flow diagrams.

---

## Supported Games

| Game | Provider | API | Verification |
|------|----------|-----|-------------|
| **Chess.com** | Chess.com | `/pub/player/{username}/stats`, `/games/{year}/{month}` | Match history with results |
| **Clash Royale** | Supercell | `/v1/players/{tag}/battlelog` | Crown-based win detection |
| **Brawl Stars** | Supercell | `/v1/players/{tag}/battlelog` | Victory-based detection |

Games are database-backed (`Game` + `Provider` models) and configurable from the admin panel.

---

## Project Structure

```
app/
  controllers/        # 10 controllers (JWT auth, matches, tournaments, support)
  models/             # 18 models (AASM state machines, encrypted fields)
  services/           # 25+ service objects (auth, matches, oracle, trust, tournaments)
  jobs/               # 9 background jobs (deposit polling, settlement, verification)
  validators/         # 5 custom validators (composable rules)
  serializers/        # 11 serializers (JSON API responses)
  javascript/
    controllers/      # 22 Stimulus controllers
    starknet/         # On-chain deposit helpers
    helpers/          # Form helpers, confirm modal
  views/              # 46 Slim templates (pages, matches, tournaments, shared)
  admin/              # ActiveAdmin panels (treasury, matches, users)

contracts/starkzeal/
  src/
    wager.cairo       # Escrow contract (700+ lines)
    errors.cairo      # Error constants
  ESCROW_FLOW.md      # Contract documentation

lib/
  api_clients/        # HTTP clients (Chess.com, Supercell, CoinGecko, Starknet RPC)

config/
  deploy.yml          # Kamal deployment (Docker + PostgreSQL)
  routes.rb           # 30+ routes (matches, tournaments, auth, support)

spec/                 # 2200+ RSpec examples
```

---

## Service Layer

All business logic lives in service objects, not controllers.

### Auth
- `Auth::NonceGenerator` — generates nonce for wallet signing
- `Auth::SignatureVerifier` — validates Starknet signature format
- `Auth::TokenIssuer` / `TokenDecoder` — JWT creation and validation (24h expiry)

### Matches
- `Matches::Creator` — creates match + creator MatchPlayer
- `Matches::Joiner` — joins challenger with pessimistic lock
- `Matches::Canceller` — cancels with consecutive-cancel limit (max 3)

### Game Verification
- `GameApi::PlayerLookup` — validates in-game names via provider API
- `GameApi::ChessComVerifier` — finds game between players, determines winner
- `GameApi::SupercellVerifier` — parses battlelog for Clash Royale / Brawl Stars

### Oracle
- `Oracle::PayloadBuilder` + `Signer` — builds settlement payloads
- `Starknet::TransactionSender` — invokes `settle` / `settle_draw` / `refund` via starkli
- `Starknet::ContractReader` — reads on-chain state (balances, commission)

### Trust
- `Trust::ScoreCalculator` — adjusts trust_score per event (+1 clean match, -15 fraud, -20 API mismatch). Auto-bans at score < 10.

### Tournaments
- `Tournaments::Creator` — creates tournament with calculated rounds
- `Tournaments::BracketGenerator` — single-elimination bracket with byes
- `Tournaments::MatchFactory` — creates Match for each bracket slot
- `Tournaments::AdvancementEngine` — advances winners through bracket

---

## Background Jobs

| Job | Trigger | What it does |
|-----|---------|-------------|
| `ConfirmDepositJob` | After deposit tx submitted | Polls Starknet RPC until tx confirmed (10 retries) |
| `AutoVerifyMatchJob` | 5 min after both deposit | Queries game API, determines winner or draw |
| `OracleSettlementJob` | After winner verified | Calls `settle()` on escrow contract |
| `OracleDrawSettlementJob` | After draw detected | Calls `settle_draw()` (commission deducted) |
| `OracleRefundJob` | Match cancelled/disputed | Calls `refund()` on escrow contract |
| `ExpireMatchesJob` | Recurring | Cancels stale waiting (2h) and pending_deposits (30m) |
| `LockTournamentJob` | Tournament full | Generates bracket + creates first-round matches |
| `TournamentAdvancementJob` | Match settled | Advances winner through tournament bracket |

---

## Real-Time (Turbo Streams)

| Channel | Updates |
|---------|---------|
| `lobby` / `lobby_game_{slug}` | New matches prepended, joined/cancelled removed |
| `match_{id}` | Deposit status, verification result, winner announcement |
| `tournament_{id}` | Participant list, bracket updates |
| `support_admin` | Disputed match notifications |

---

## Admin Panel

ActiveAdmin with role-based access (CanCanCan):

| Role | Access |
|------|--------|
| **super_admin** | Everything: treasury withdraw, set commission, user management, feature flags |
| **support** | Read-only matches/users/tournaments + manage support tickets |

### Treasury Dashboard
- Token balances (escrow + oracle wallets)
- Locked funds (active matches + tournaments)
- Commission earned (settled matches)
- Withdraw to oracle wallet
- Set commission rate on-chain

---

## Rate Limiting (Rack::Attack)

| Endpoint | Limit |
|----------|-------|
| `/auth/nonce` | 10/min |
| `/auth/verify` | 5/20s |
| `/admin/sign_in` | 5/30s |
| `/admin/treasury/withdraw` | 3/10min |
| `POST /matches` | 3/min |
| `GET /invite/*` | 20/min |
| All writes | 60/min |

---

## Development

### Prerequisites

- Ruby 3.4.8
- PostgreSQL 16
- Node.js (for Tailwind/Sass watchers)
- [Scarb](https://docs.swmansion.com/scarb/) (Cairo package manager)
- [starkli](https://github.com/xJonathanLEI/starkli) (Starknet CLI)

### Setup

```bash
bin/rails db:create db:migrate db:seed
bin/dev   # starts Rails + Tailwind + Sass watchers
```

### Commands

```bash
bin/dev                              # Start dev server
bundle exec rspec                    # Run all specs (2200+)
bundle exec rubocop                  # Lint (Omakase + performance + rspec)
bundle exec brakeman --no-pager      # Security scan
bundle exec bundler-audit            # Gem vulnerability audit
cd contracts/starkzeal && scarb build # Build Cairo contracts
```

### Contract Deployment

```bash
bin/setup-testnet   # Build, declare, deploy to Sepolia
bin/setup-mainnet   # Build, declare, deploy to mainnet
```

---

## Deployment

Deployed via [Kamal](https://kamal-deploy.org/) with Docker:

```bash
kamal setup          # First deploy
kamal deploy         # Rolling deploy
kamal console        # Rails console
kamal logs -f        # Live logs
kamal deploy-contract # Deploy Cairo contract
```

**Production stack:** Single-host PostgreSQL, Puma (2 workers, 5 threads), Solid Queue (3 threads), SSL enforced, Sentry monitoring.

---

## Testing

```
2200+ RSpec examples covering:
  - Models (validations, state machines, scopes)
  - Services (all business logic)
  - Jobs (deposit confirmation, settlement, verification)
  - Requests (all endpoints with auth)
  - Validators (custom rule compositions)
  - Serializers (JSON output)
```

---

## Security

### Application
- JWT auth with 24h expiry (no session cookies for users)
- CSRF protection on HTML endpoints
- Content Security Policy (report-only)
- Rack::Attack rate limiting on all sensitive endpoints
- Trust score system with auto-ban
- Feature flags for match/tournament creation
- Encrypted provider API keys
- Brakeman + bundler-audit in CI

### Smart Contract
- CEI pattern (no reentrancy)
- Checks on every state-mutating function
- Commission capped at 20%
- Emergency refund by owner if oracle key lost
- Pausable deposits
- Upgradeable via UUPS pattern
- `renounce_ownership` disabled

---

## License

Proprietary. All rights reserved.
