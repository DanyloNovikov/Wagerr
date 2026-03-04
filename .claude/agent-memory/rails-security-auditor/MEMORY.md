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

See: security-findings.md for full audit trail.
