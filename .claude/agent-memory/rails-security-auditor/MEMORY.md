# StarkZeal Security Auditor — Persistent Memory

See topic files for detail. Lines after 200 are truncated — keep this concise.

## Auth & Controller Patterns
- JWT auth via `JwtAuthenticatable` concern; `authenticate_user_from_token!` as `before_action`.
- `AUTH_ACTIONS` constant on each controller declares which actions require auth.
- `show_by_invite` is intentionally unauthenticated (invite links work for non-users).
- `Matches::Canceller` enforces creator-only authorization in the service layer (correct pattern).
- Authorization lives in service objects, not controllers — check both layers when auditing.

## Serializer Pattern
- `BaseSerializer#initialize(record)` — single positional arg.
- `MatchSerializer` overrides with `initialize(record, viewer: nil)` — keyword arg for context.
- `invite_code` is gated behind `viewer_is_participant?` — do not emit to non-participants.
- When adding serializer context (current_user visibility gating), extend via keyword arg, call `super(record)`.
- `MatchSerializer.many(collection)` uses `BaseSerializer.many` which calls `new(record)` — no viewer context. For viewer-sensitive endpoints call `.map { |m| MatchSerializer.new(m, viewer: u).as_json }` directly.

## Known Risks (Accepted / Tracked)
- JWT stored in `localStorage` — XSS-vulnerable by design (MVP decision). Document but do not "fix" without product sign-off.
- `SignatureVerifier` is format-only (MVP) — does not do real Starknet cryptographic verification. Flag on every audit.
- CSP is `report_only: true` — not enforced in production. Track until flipped to enforcing.

## Rate Limiting
- `config/initializers/rack_attack.rb` exists as of 2026-03-04.
- Throttles: auth/nonce 10/60s, auth/verify 5/20s, matches/create 3/60s, invite/lookup 20/60s, api/writes 60/60s.
- Returns 429 with `Retry-After` header.
- KNOWN GAP (2026-03-04): `invite/lookup` throttle only covers `/invite/` prefix, NOT `/tournament-invite/` — must be patched.

## Invite Code Security (Private Matches feature, 2026-03-04)
- Codes are 8-char uppercase alphanumeric (SecureRandom.alphanumeric(8).upcase) — ~2.8 trillion combinations.
- DB has partial unique index on invite_code where NOT NULL.
- `show_by_invite` validates code format (/\A[A-Z0-9]{8}\z/) before DB query to reject probes cheaply.
- Scoped to `private: true` to prevent public match data surfacing via invite endpoint.
- Rack::Attack throttle on /invite/* is the primary brute-force defence.
- Timing attacks are low-risk because PostgreSQL index lookup is constant-time for fixed-length strings and code space is large; secondary mitigation is Rack::Attack rate limiting.

## Filter Parameters
- Filtered: passw, email, secret, token, _key, crypt, salt, certificate, otp, ssn, cvv, cvc, signature, nonce.
- `invite_code` is NOT filtered — it is not a secret at the application layer (it's in URLs). Acceptable.

## Patterns to Watch
- `MatchSerializer.many(...)` in `BaseSerializer` does not forward `viewer:` context — always use `.map` for viewer-sensitive lists.
- `show_by_invite` is unauthenticated and publicly routable at `GET /invite/:code` — any future data added to the show view must be audited for unauthenticated access.
- Private match Turbo Stream (`turbo_stream_from "match_#{id}"`) is not auth-gated at the channel level — stream name is guessable by ID. Track for future fix (ActionCable signed streams).
- Validator `&.` nil-guard on security gates: `p[:user]&.banned?` / `p[:user]&.can_create_match?` silently passes when user is nil — use explicit nil checks on all security predicates.
- `before_action :set_tournament` is overridden inside `show` action body — security checks placed in `set_tournament` will not apply to `show`. Watch this pattern in all resource controllers.
- `starknet_address` should NEVER appear in participant serializers (TournamentParticipantSerializer emits it — flagged CRITICAL in 2026-03-04 tournament audit).
- Registration race condition pattern: validate capacity BEFORE transaction, then re-check INSIDE transaction after acquiring row lock. Both checks are required.
- When adding a new route with invite-code lookup, always extend Rack::Attack to cover it.

## Tournament Feature Security (2026-03-04 audit — BLOCKED, 3 CRITICAL 4 HIGH unresolved)
- Race condition: capacity check in validator fires before row lock in Registrar (CRITICAL)
- IDOR: show action unauthenticated, starknet_address in TournamentParticipantSerializer (CRITICAL)
- Nil-user passthrough in validators via &. guards (CRITICAL)
- Private tournament show accessible by ID without invite code (HIGH)
- /tournament-invite/:code unthrottled (HIGH)
- AdvancementEngine accepts arbitrary winner_participant with no match-membership check (HIGH)
- generate_unique_invite_code cross-checks Match model — TOCTOU and hidden dependency (HIGH)

## Starknet Shell Services (2026-03-05 audit)
- `Open3.capture3(*array)` pattern is correct — no shell injection. Risk is argument injection via unvalidated calldata values.
- `contract_match_id` is a string column, admin-editable. Always validate with `Integer(val, 10)` before passing to TransactionSender. A zero or non-integer value silently targets wrong on-chain match (HIGH — UNRESOLVED).
- `JwtSecret.key` returns raw `secret_key_base` — should use `key_generator.generate_key("starkzeal_jwt_signing", 32)` for key isolation (MEDIUM — UNRESOLVED).
- `URL_RE` regex has potential ReDoS on path segment — replace with `URI.parse` check (MEDIUM — UNRESOLVED).
- Error messages from `validate_address!` / `validate_url!` / starkli stderr echo input into exceptions and DB oracle_tx.error_message — strip before raising (MEDIUM — UNRESOLVED).
- `TokenAmountFormatter.display` uses Float division — loses precision for amounts > 2^53 wei. Use BigDecimal (MEDIUM — UNRESOLVED).
- `broadcast_match_content` is now a model method used broadly — all callers inherit unauthenticated stream risk. Stream name `match_#{id}` is guessable. Use signed streams (LOW — TRACKED).
- `STARKLI_PATH` uses `File.expand_path("~")` — sensitive to `HOME` env var override in containers (INFO).
- `FELT_DECIMAL_RE` admits values > Starknet field prime — add numeric range check (LOW — UNRESOLVED).
- `InviteCodeGenerator.generate_unique` has unbounded loop — add max_attempts guard (LOW — UNRESOLVED).

## Support Feature Security (2026-03-05 audit — FIXED, all actionable findings resolved)
- Race condition in `SupportTicketChannel#rate_limited?`: read+write not atomic — TTL renewed on every write. FIXED: use `cache.write(key, 0, unless_exist: true)` then `cache.increment(key)`.
- `initial_body` had no validation in `TicketCreationValidator` (presence + length). FIXED: added `Rules::Presence` + `Rules::Length` rules, and pass `initial_body:` from `TicketCreator` to validator.
- `match_id` in ticket creation validated only existence, not user membership. FIXED: scoped to `match_players` join on `user_id`.
- Nil-user guard in validator iterated all rules before raising. FIXED: raise `ValidationError` immediately in first rule so subsequent rules never see nil user.
- `SupportAdminChannel#reply` allowed writes to closed/resolved tickets. FIXED: added `ticket.accepting_messages?` guard before body processing.
- `_appendMessage` in JS used `innerHTML` with user data (mitigated by `_escapeHtml`, but fragile). FIXED: replaced with explicit `createElement`/`textContent` DOM construction.
- `SupportAdminChannel` broadcasts to static `support_admin` stream — correct, admin-only gate is in `subscribed`. No action needed.
- `ApplicationCable::Connection` dual JWT+Warden auth: correct. JWT via `request.params[:token]`, admin via Warden session. Rejects if neither present.
- Migration constraints: status check constraint and partial unique index (one active ticket per user) are correct and complete.

## Patterns to Watch (additions from Support audit)
- ActionCable rate limiting MUST use `cache.write(unless_exist:)` + `cache.increment` — never read-then-write which resets TTL and is non-atomic.
- Admin channels must guard state-transition methods (reply, resolve) with the same `accepting_messages?` check as user channels.
- `BaseValidator` nil-user guard pattern: always raise immediately in first rule, do not rely on `&&` guards in subsequent rules.

See: security-findings.md for full audit trail.
