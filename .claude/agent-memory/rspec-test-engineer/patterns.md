---
name: RSpec patterns and gotchas for StarkZeal
description: Model/service spec patterns, factory gotchas, and common test failures with fixes
type: feedback
---

## Provider Model — validate_presence_of(:slug) Gotcha

`validate_presence_of(:slug)` fails with Shoulda Matchers because `before_validation :generate_slug`
regenerates slug from name when slug is nil, so the validator never sees a blank slug.
Fix: skip the Shoulda matcher and write a behavioral test instead:

```ruby
it "is invalid when slug is blank after generation (name is blank)" do
  provider = build(:provider, name: nil, slug: nil)
  expect(provider).not_to be_valid
  expect(provider.errors[:slug]).to be_present
end
```

Any model that auto-fills an attribute in a before_validation callback cannot be tested
with `validate_presence_of` for that attribute.

## Idempotency Tests — always use let! for the pre-existing record

When testing "does not create a new X" idempotency paths, the pre-existing record must be
created BEFORE the `expect { }.not_to change(...)` block is evaluated.

Use `let!` (not `let`) for the existing record:

```ruby
let!(:existing_match) { create(:match, :pending_deposits) }
```

Using plain `let` causes the record to be created lazily inside the `expect { }` block,
making the count change by 1 even though no duplicate was created — false failure.

## Trust::ScoreCalculator — AUTO_BAN_THRESHOLD boundary

The condition is `new_score < AUTO_BAN_THRESHOLD` (strictly less than, not <=).
Score of exactly 10.0 does NOT trigger a ban.

To test "score lands exactly at threshold — no ban", use:
- `initial_score: 25.0` + `:fraud_detected` (-15) → lands at 10.0 exactly

To test "score drops below threshold — ban triggered", use:
- `initial_score: 15.0` + `:fraud_detected` (-15) → lands at 0.0 (clamped)
- Or `initial_score: 24.0` + `:fraud_detected` (-15) → lands at 9.0

## Tournaments::MatchFactory — TournamentMatch requires explicit participant associations

When building a `tournament_match` for MatchFactory specs, you must explicitly set
`player1_participant:` and `player2_participant:` — the factory does not create them by default.

```ruby
let(:tournament_match) do
  create(:tournament_match,
    tournament: tournament,
    player1_participant: participant1,
    player2_participant: participant2)
end
```

Also: `TournamentParticipant` validates `user_id` uniqueness per tournament — use different
users for participant1 and participant2.

## GameApi Verifier Patterns
- Verifiers use display names (not tags) in result hash — `winner_name: "PlayerOne"` not `"#TAG"`
- Stub via `instance_double(ApiClients::ChessCom/Supercell)` — NOT Faraday test adapter
- ChessCom cross-month: stub both months separately with `.with(anything, year, month)`
- Nil battleTime in Supercell fixtures: use sentinel `:default` to distinguish nil from missing

## Match / Tournament Common Patterns
- Matches::Canceller guard order: (1) only creator, (2) not in progress, (3) cancel limit
- `was_waiting` captured BEFORE `cancel!` for lobby broadcast decision
- `let(:the_match)` avoids conflict with RSpec `match` matcher (same for `let(:record)`)
- `GameStatSerializer` does NOT inherit BaseSerializer — has own `.many`
- For `.many` tests with unique-per-user DB constraints: use distinct users per record
- Test validator rules in isolation: `rule.call(params, errors)` — no full validator needed
