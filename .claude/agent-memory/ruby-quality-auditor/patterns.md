# Architecture & Patterns — StarkZeal

## Directory Map

- `app/controllers/` — ApplicationController, AuthController, MatchesController, UsersController, PricesController, PagesController
- `app/controllers/concerns/jwt_authenticatable.rb` — JWT auth concern
- `app/services/auth/` — NonceGenerator, SignatureVerifier, TokenIssuer, TokenDecoder
- `app/services/matches/` — Creator, Joiner, Canceller
- `app/services/game_api/` — BaseVerifier, ChessComVerifier, SupercellVerifier, PlayerLookup
- `app/services/oracle/` — Signer (SHA256 placeholder), PayloadBuilder
- `app/services/starknet/` — ContractReader, TokenTransfer, TransactionSender (all use Open3+starkli)
- `app/services/trust/` — ScoreCalculator
- `app/services/prices/` — Fetcher (CoinGecko, 5min cache)
- `app/validators/` — BaseValidator, MatchCreationValidator, MatchJoinValidator; Rules: Presence, Numericality, Length, Custom
- `app/serializers/` — BaseSerializer, MatchSerializer, UserSerializer, MatchPlayerSerializer, TokenSerializer, GameStatSerializer
- `app/models/` — User, Match (AASM), MatchPlayer, Game, Token, Chain, Provider (encrypted api_key), Verification, OracleTransaction
- `app/jobs/` — ConfirmDepositJob, AutoVerifyMatchJob, OracleSettlementJob, OracleRefundJob, ExpireMatchesJob
- `app/admin/` — ActiveAdmin panels; Treasury page has real withdrawal action
- `lib/api_clients/` — Base (Faraday), ChessCom, Supercell, CoinGecko, StarknetRpc

## Known False Positives in Brakeman

The three Command Injection warnings are partially false positives in that all arguments
are passed as an array (not a shell string), so shell metacharacter injection is prevented
by the array form of Open3.capture3. However, the underlying values (contract addresses,
RPC URLs) are sourced from the DB without allowlist validation, which is still a real risk
if DB values are compromised. These should be documented in a `.brakeman.ignore` file with
a clear justification, and input validation added on Chain/Token model fields.

## Pagination Risk Pattern

MatchesController#my_matches:
  .limit(params[:per_page] || 20)
  .offset(params[:offset] || 0)
No maximum enforced — can trigger large queries. Cap at 100 per_page.

## Starknet Address Validation

`StarknetAddressable` concern validates format on the User model.
`Auth::NonceGenerator` accepts raw input but passes through model validation on `user.save!`.
The risk is `find_or_initialize_by` succeeds even with an invalid address, and the error
only surfaces at save time. The error is rescued in ApplicationController as RecordInvalid
(not ValidationError), so the error message format may differ from other API errors.
