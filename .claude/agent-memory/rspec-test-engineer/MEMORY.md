# RSpec Test Engineer Memory — StarkZeal

## Critical Gotchas

### AASM::InvalidTransition constructor — correct signature
`raise AASM::InvalidTransition, "message"` fails — the constructor requires a real AASM object.
Correct signature (confirmed by runtime): `AASM::InvalidTransition.new(object, event_name, state_machine_name, failures_array)`
Example: `AASM::InvalidTransition.new(match, :cancel, :default, [])`
Note: argument order is `(object, event_name, state_machine_name, failures)` — NOT `(object, event_name, failures, state_machine_name)`.
Passing `[]` as the third arg causes `AASM::UnknownStateMachineError: There is no state machine with the name '[]'`.

Use `and_wrap_original` with `allow_any_instance_of(Match)` + counter to raise on the Nth call:
```ruby
call_count = 0
allow_any_instance_of(Match).to receive(:cancel!).and_wrap_original do |original, *args|
  call_count += 1
  call_count == 1 ? raise(AASM::InvalidTransition.new(match, :cancel, :default, [])) : original.call(*args)
end
```

### Verification DB constraint: chk_verifications_confirmed_has_winner
`status = 'confirmed'` requires `winner_user_id IS NOT NULL`. Creating a confirmed Verification without `winner_user_id` raises `ActiveRecord::CheckViolation`.
In `auto_verify_match_job.rb`, the `create_verification` call inside the transaction now accepts `winner_user_id:` keyword arg and passes it at creation time.
Verification factory has a `:confirmed` trait: `{ status: "confirmed", winner_user: association(:user) }`. Always use it when you need a confirmed verification.

### find_each yields fresh AR instances — let variable stubs don't work
`find_each` loads records from DB as new AR objects, NOT the object stored in `let(:record)`.
`allow(record).to receive(...)` stubs the variable instance only — the stub has NO effect on the fresh instance loaded by `find_each`.
To stub behavior across `find_each`, you must use `allow_any_instance_of(Model)`.

### AASM rescue test pattern (ExpireMatchesJob)
The job rescues `AASM::InvalidTransition` per-record. Use `allow_any_instance_of` + `and_wrap_original` with a call counter to raise on the first call and proceed normally on subsequent calls. See AASM::InvalidTransition constructor note above for the correct `.new(object, event_name, :default, [])` signature.

### Starknet::TransactionSender cannot be instantiated in tests without config
`Starknet::TransactionSender.new` raises `TransactionError` in tests if chain/starkli config is missing.
Always stub at the class level: `allow(Starknet::TransactionSender).to receive(:new).and_return(instance_double(...))`

### Job spec: broadcast silencing pattern
In job specs, silence broadcasts globally in `before`:
```ruby
allow_any_instance_of(Match).to receive(:broadcast_match_content)
allow_any_instance_of(Match).to receive(:broadcast_lobby_prepend)
allow_any_instance_of(Match).to receive(:broadcast_lobby_remove)
```

### let(:match) naming conflict
Never use `let(:match)` inside an `it` block that also uses the RSpec `match` matcher.
`match.some_method` resolves to the RSpec built-in `match` method (which requires a pattern
argument), NOT the let variable. Use `let(:record)` or `let(:the_match)` instead for match model specs.
Confirmed in `spec/models/match_spec.rb` — renamed to `let(:record)` in `describe "#generate_invite_code!"`.

### ActiveRecord::RecordNotFound in request specs
`find_by!` raising `RecordNotFound` does NOT propagate as a Ruby exception in request specs.
ApplicationController rescues it. Behavior depends on request format:
- JSON / XHR requests → `render json: { error: "Not found" }, status: :not_found`
- HTML requests → `redirect_to root_path, alert: "Record not found"` (302)
So for HTML actions (e.g., `show_by_invite`): assert `redirect_to(root_path)`, not `raise_error` or 404.

### response.parsed_body for HTML responses
`response.parsed_body` returns a Nokogiri document for HTML responses, not a hash.
Calling `.dig(...)` on it raises `NoMethodError`. If testing that a scope excludes records,
query the DB directly (`Model.scope.pluck(:id)`) instead of parsing the HTML response body.

## ApplicationController Rescue Behavior
- `BaseValidator::ValidationError` → 422 JSON with `{ errors: e.field_errors }`
- `ActiveRecord::RecordNotFound` → 404 JSON (if JSON/XHR) OR redirect to root_path (if HTML)

## Key Architecture Notes
- `MatchesController#show_by_invite` is HTML-only, no JSON format
- Route helper: `match_invite_path(code: ...)` — route is `get "invite/:code", as: :match_invite`
- `Match.open_lobby` scope: `WHERE status='waiting' AND private=false AND creator deposited=true`
- `generate_invite_code!` loops until unique; uses `SecureRandom.alphanumeric(8).upcase`
- `LobbyBroadcastable#broadcast_lobby_prepend` returns early (`return if self.private?`) — no broadcast call at all

## Factory Patterns
- `:private` trait on match: `{ private: true, invite_code: sequence }` — see `spec/factories/matches.rb`
- `:with_creator` trait: transient `creator_user`, creates match_player after create
- Token factory uses `find_or_create_by(code: code)` — always call `create(:token)` as `let!` to ensure it exists before service calls

## Broadcast Testing Pattern
Use `expect(record).to receive(:broadcast_prepend_to).with(stream, hash_including(...))` for Turbo broadcasts.
Use `allow(record).to receive(:broadcast_prepend_to) { |stream, **| array << stream }` to capture which streams were targeted.

## External Services
- `GameApi::PlayerLookup` calls `provider.active?` — if provider is inactive, `exists?` returns true (no HTTP call)
- Chess.com and Supercell API calls only happen when `game.provider` is active
- WebMock is NOT in the Gemfile. Use Faraday test adapter instead for all HTTP stubs.

## Faraday Test Adapter Pattern
WebMock is not available. Use `Faraday::Adapter::Test::Stubs` to stub HTTP calls.
Build a stubbed connection, then `allow(client).to receive(:connection).and_return(conn)`.

**Critical path resolution rule:** The test adapter matches on the *full path relative to the host*.
When base_url is `https://api.clashroyale.com/v1`, `conn.get("players/%23TAG")` resolves to
path `/v1/players/%23TAG`. Stubs must include the path prefix from the base URL:

```ruby
stubs.get("/v1/players/%23ABC123") { [200, {}, body] }   # correct
stubs.get("players/%23ABC123")     { [200, {}, body] }   # WRONG — raises Stubs::NotFound
```

Use `instance_double(Faraday::Connection)` when you want to stub raises (e.g., URI::InvalidURIError,
Faraday::ConnectionFailed) without a real Faraday connection at all.

Spec location: `spec/lib/api_clients/supercell_spec.rb` (37 examples).

## DB Constraints to Know
- `chk_tournaments_max_participants_power_of_2`: max_participants must be 4, 8, 16, or 32. Never use 1, 2, 3, etc. in tournament factory overrides.
- `idx_tournament_matches_on_tid_round_slot`: unique index on (tournament_id, round_number, slot_number). Never call BracketGenerator twice on the same tournament in a test.

## TimeHelpers
`freeze_time` and `travel_to` require `ActiveSupport::Testing::TimeHelpers` included in `rails_helper.rb`. Added: `config.include ActiveSupport::Testing::TimeHelpers`. This is now in the project.

## Tournament Architecture Notes
- Route: `get "tournament-invite/:code", as: :tournament_invite` — helper: `tournament_invite_path(code: ...)`
- `Tournament.open_lobby`: WHERE status='registration' AND private=false, ordered by created_at DESC
- `TournamentBroadcastable#broadcast_lobby_prepend` returns early if private? (same as LobbyBroadcastable)
- `TournamentBroadcastable#broadcast_bracket_update` calls `broadcast_replace_to("tournament_#{id}", ...)`
- Invite code uniqueness: checks BOTH Tournament.exists?(invite_code:) AND Match.exists?(invite_code:)
- `Tournament.cancel!` sets `completed_at` (not just `cancelled_at`) via AASM after callback

## Bracket Generator Test Patterns
- 5-player tournament (max: 8): slots=[p1..p5,nil,nil,nil] → 2 seeded matches + 1 bye + 1 empty match in round 1
- 6-player tournament (max: 8): slots=[p1..p6,nil,nil] → 3 seeded matches + 0 byes + 1 empty match in round 1
- When testing BracketGenerator, use `before { call_generator(tournament) }` and never call the generator again in `it` blocks — unique index violation.
- For advancement tests, build the bracket manually (don't call BracketGenerator) to control player slots precisely.

## AdvancementEngine Notes
- Accepts `skip_broadcast: true` to suppress `broadcast_bracket_update` in tests
- Idempotency: returns early if `tournament_match.winner_participant_id` is already set
- On final match: sets `tournament.winner`, calls `tournament.complete!`, calls `Trust::ScoreCalculator.new(event: :clean_match)`
- `MATCH_CREATION_THRESHOLD = 30.0` (minimum trust_score to participate in tournaments)

## lib/ Module Specs (spec/lib/)
- `private_module_function` does not exist in Ruby 3.x — found bug in `token_amount_formatter.rb`, fix with `private :strip_zeros`
- `Starknet::U256.parse` raises `ArgumentError` for empty arrays and nil — do NOT test `parse([]) => 0`
- `GameDefaultUpdater` unchanged-name guard: test with `freeze_time` and compare `updated_at`, not stubs
- No `UserGameSetting` factory — create settings via `GameDefaultUpdater.call(...)` in `before` block
- Job specs: auto_verify(33), confirm_deposit(19), oracle_settlement(22), oracle_refund(13), expire_matches(13)
- Lib specs: starknet/constants(36), starknet/validations(34), starknet/u256(18), token_amount_formatter(14), invite_code_generator(12), chess_com_username(9), jwt_secret(2), tournament_math(13), game_default_updater(9)

## Rails.cache in test environment (:null_store)
`config.cache_store = :null_store` in `config/environments/test.rb`.
`Rails.cache.fetch` ALWAYS evaluates its block — writes are no-ops, reads always miss.
Do NOT use `Rails.cache.write` to warm the cache in tests; the next `.fetch` ignores it.

**Pattern for cache-hit tests:** stub `Rails.cache.fetch` directly:
```ruby
allow(Rails.cache).to receive(:fetch)
  .with(Prices::Fetcher::CACHE_KEY, expires_in: Prices::Fetcher::CACHE_TTL)
  .and_return(cached_value)
```

**Pattern for "cache called with right key/TTL" tests:** use `.and_call_original` so the block
still runs (preventing HTTP calls from going unstubbed):
```ruby
expect(Rails.cache).to receive(:fetch)
  .with(key, expires_in: ttl)
  .and_call_original
```

## Open3.capture3 Stubbing Pattern
For `Starknet::ContractReader` and `Starknet::TokenTransfer`, mock `Open3.capture3`.
Always stub file-existence checks in `before` so `initialize` succeeds:
```ruby
before do
  allow(Chain).to receive(:current_rpc_url).and_return(rpc_url)
  allow(File).to receive(:exist?).and_call_original
  allow(File).to receive(:exist?).with(Starknet::Constants::STARKLI_PATH).and_return(true)
  allow(File).to receive(:exist?).with(Starknet::Constants::ACCOUNT_PATH).and_return(true)
end
```
Use `instance_double(Process::Status, success?: true/false)` for the status object.
`Open3.capture3` returns `[stdout, stderr, status]` (env hash is first arg for TokenTransfer).

## Auth::SignatureVerifier Production Guard
`raise NotImplementedError` fires immediately in `Rails.env.production?`.
To test this in specs: `allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))`.
The production check runs before any signature validation.

## Service / Validator / Serializer / Channel Spec Locations
All spec counts and detailed patterns are in `support-feature.md` (support), `patterns.md` (GameApi, match, tournament).
Key service specs: auth(17+12+10+11), oracle(13+8), starknet(14+13), prices(16), game_api(11+35+47+23), matches/canceller(20).
Key validator specs: base(14), rules/*(10+18+6+15), match_creation(20), match_join(13), tournament_creation(24), tournament_registration(14), support/ticket_creation(26).
Key serializer specs: base(5), token(11), user(11), match_player(10), match(14), game_stat(11), tournament_*(8+19+24), support/*(10+14+11).
Key channel specs: support_ticket_channel(21), support_admin_channel(11), connection(8).

## GameApi Verifier Patterns
- Verifiers use display names (not tags) in result hash — `winner_name: "PlayerOne"` not `"#TAG"`
- Stub via `instance_double(ApiClients::ChessCom/Supercell)` — NOT Faraday test adapter
- ChessCom cross-month: stub both months separately with `.with(anything, year, month)`
- Nil battleTime in Supercell fixtures: use sentinel `:default` to distinguish nil from missing

## Support Feature
See `support-feature.md`. Key gotchas:
- `Rails.cache.increment` returns nil in null_store — always stub in channel specs
- `subscription.streams` not `streams` in RSpec channel specs (NameError otherwise)
- One active ticket per user DB constraint — use different users in `.many` tests
- SupportAdminChannel does NOT rescue TicketClosedError (SupportTicketChannel does)
- Expired JWT needs `travel_to(25.hours.ago)` — `Auth::TokenIssuer::EXPIRY = 24.hours`
- `rescue` inside `expect { }` block literal is a SyntaxError — use begin/rescue instead

## CanCanCan / ActiveAdmin::Page Construction in Specs
`ActiveAdmin::Page.new(namespace, name, options)` — namespace must respond to `.name`.
Passing a plain string `"admin"` raises `NoMethodError: undefined method 'name' for String`.
Use a Struct that mimics the namespace object:
```ruby
def admin_page(page_name)
  namespace_stub = Struct.new(:name, :module_name).new("admin", nil)
  ActiveAdmin::Page.new(namespace_stub, page_name, {})
end
```
Define this as a helper method in the describe block (no `let` needed — it's a pure factory).
The Ability condition `can :read, ActiveAdmin::Page, name: "Dashboard", namespace_name: "admin"` checks
both the `name` attribute (= `@name`) and `namespace_name` (= `namespace.name.to_s`) on the instance.

## Validator / Serializer / Match Spec Patterns
See `patterns.md` for full details. Key points:
- `validate_presence_of` fails for auto-filled attributes (before_validation callbacks) — write behavioral test instead
- Always use `let!` (not `let`) for pre-existing records in idempotency "does not create" tests
- `Trust::ScoreCalculator` AUTO_BAN_THRESHOLD is strictly less-than (<10.0); 10.0 exact does NOT ban
- `Tournaments::MatchFactory` needs explicit `player1_participant:` / `player2_participant:` on tournament_match
