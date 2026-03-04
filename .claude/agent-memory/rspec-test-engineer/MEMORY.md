# RSpec Test Engineer Memory — StarkZeal

## Critical Gotchas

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
- WebMock/VCR needed only when provider is active in test setup

## Detailed Notes
See `patterns.md` for shared_examples and factory trait patterns.
