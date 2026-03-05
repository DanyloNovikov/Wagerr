# Support Feature Test Patterns

## Key Implementation Facts (Discovered from Reading Source)

### TicketCreationValidator — actual rules (not what the task description said)
- Rule 1: guard that raises immediately when `user: nil` — the raise fires from BOTH `validate!` and `valid?`
- Rule 2: one active ticket per user (open OR in_progress) — unique index `index_support_tickets_one_active_per_user`
- Rules 3+4: subject presence + length (min: 5, max: 255)
- Rules 5+6: **initial_body** presence + length (min: 1, max: 4000) — the task description omitted this
- Rule 7: match_id must belong to the requesting user via match_players join (NOT just existence)
  - Error message: `"Match not found or does not belong to you"` (not just "Match not found")

### MessageCreator — actual implementation
- Raises `Support::MessageCreator::TicketClosedError` if `ticket.accepting_messages?` is false
- Wraps everything in `ActiveRecord::Base.transaction`
- Auto-start on admin reply is inside the transaction

### SupportTicketChannel.rate_limited? — actual implementation
```ruby
Rails.cache.write(key, 0, expires_in: RATE_LIMIT_WINDOW.seconds, unless_exist: true)
count = Rails.cache.increment(key)  # returns nil in null_store!
count > RATE_LIMIT_MAX
```
`Rails.cache.increment` returns **nil** in the null_store, causing `NoMethodError: undefined method '>' for nil`.
**Always stub `Rails.cache.increment` in channel specs** — and `Rails.cache.write` too:
```ruby
before do
  allow(Rails.cache).to receive(:write)
  allow(Rails.cache).to receive(:increment).and_return(1)
end
```

### SupportAdminChannel — does NOT rescue TicketClosedError
`SupportTicketChannel#send_message` rescues `TicketClosedError`.
`SupportAdminChannel#reply` does NOT rescue it — the error propagates through ActionCable.
In channel specs, catch it explicitly when needed.

## DB Constraints

### index_support_tickets_one_active_per_user
One active (open/in_progress) ticket per user at a time. Unique DB index.
- `.many` serializer tests need different users per ticket, OR use closed/resolved tickets
- Test isolation: each user can only have one open/in_progress ticket

## ActionCable Channel Spec Patterns (RSpec)

### `subscription.streams` not `streams`
In RSpec `type: :channel` examples, use `subscription.streams` to check streaming:
```ruby
subscribe
expect(subscription.streams).to include("support_ticket_#{ticket.id}")
```
`streams` (without `subscription.`) does NOT exist as a method — will raise `NameError`.

### `rescue` inside `expect { }` blocks
Ruby does NOT allow `rescue` inside a block literal passed to a method call.
Use a local variable or wrap with begin/rescue instead:
```ruby
# WRONG — SyntaxError
expect { perform :action rescue SomeError }.not_to change(Model, :count)

# CORRECT
count_before = Model.count
begin; perform :action; rescue SomeError; nil; end
expect(Model.count).to eq(count_before)
```

### stub_connection for channels
```ruby
stub_connection(current_user: user, current_admin_user: nil)         # user channel
stub_connection(current_user: nil, current_admin_user: admin_user)   # admin channel
```

### Warden mock in connection specs
`find_admin_user` calls `env["warden"]&.user(:admin_user)` with a **symbol** argument:
```ruby
warden_mock = instance_double("Warden::Proxy")
allow(warden_mock).to receive(:user).with(:admin_user).and_return(admin_user)
connect "/cable", env: { "warden" => warden_mock }
```

### Expired JWT token in channel connection spec
`Auth::TokenIssuer::EXPIRY = 24.hours`. To get a truly expired token:
- `travel_to(25.hours.ago)` — must exceed the 24h expiry window
- `travel_to(2.hours.ago)` produces a token valid for ~22 more hours — NOT expired

## Controller / Route Patterns

### Support::TicketsController#set_ticket (singular resource, no :id in route)
```ruby
@ticket = current_jwt_user.support_tickets.find(params[:id] || current_jwt_user.support_tickets.active.first&.id)
```
- `close` and `reopen` are on a singular resource — no `:id` in the path
- Pass `params: { id: ticket.id }` explicitly to target a specific ticket
- Fallback to `active.first` only works if user has an active ticket
- For `reopen` on a closed/resolved ticket without passing `id`, the find(nil) blows up → redirect to root

### Route helpers for singular resource actions
```ruby
post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
```

## Spec File Locations (Support Feature)
- `spec/factories/support_tickets.rb` — traits: :in_progress, :resolved, :closed, :with_match
- `spec/factories/support_messages.rb` — traits: :from_admin
- `spec/factories/admin_users.rb` — created new; uses devise sequence email pattern
- `spec/models/support/ticket_spec.rb` (42 examples)
- `spec/models/support/message_spec.rb` (16 examples)
- `spec/validators/support/ticket_creation_validator_spec.rb` (26 examples)
- `spec/services/support/ticket_creator_spec.rb` (18 examples)
- `spec/services/support/message_creator_spec.rb` (16 examples)
- `spec/serializers/support/message_serializer_spec.rb` (10 examples)
- `spec/serializers/support/ticket_serializer_spec.rb` (14 examples)
- `spec/serializers/support/ticket_summary_serializer_spec.rb` (11 examples)
- `spec/requests/support/tickets_spec.rb` (38 examples)
- `spec/channels/application_cable/connection_spec.rb` (8 examples)
- `spec/channels/support_ticket_channel_spec.rb` (21 examples)
- `spec/channels/support_admin_channel_spec.rb` (11 examples)
Total: 210 examples, 0 failures
