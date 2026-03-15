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
- Throttles: auth/nonce 10/60s, auth/verify 5/20s, matches/create 3/60s, invite/lookup 20/60s, api/writes 60/60s, admin/login 5/30s (added 2026-03-05), admin/treasury/withdraw 3/600s (added 2026-03-05).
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

## ActiveAdmin Panel Security (2026-03-05 audit — FIXED, all actionable findings resolved)
- AdminUser uses Devise `database_authenticatable, recoverable, rememberable, validatable, lockable, timeoutable`. Lock: 5 failed attempts, unlock after 1 hour. Timeout: 30 minutes.
- Admin login throttled via Rack::Attack: `admin/login` 5/30s per IP at `POST /admin/sign_in`.
- `permit_params :status, :winner_id` REMOVED from matches.rb — these fields bypassed AASM state machine. Only `:dispute_reason` is permitted.
- `resolve_dispute` now scopes `User.find` to `resource.match_players` — prevents assigning arbitrary user as winner.
- `Token#logo_url` validated to `https?://` scheme at model level — prevents javascript: URI injection via image_tag.
- Two hardcoded secret candidates removed from devise.rb comments (secret_key and pepper lines).
- Devise `password_length` raised from 6 to 12 characters.
- Migration `20260305210000_add_lockable_to_admin_users.rb` adds `failed_attempts`, `locked_at`, `unlock_token` columns.
- `para(msg.body)` in support_tickets admin IS safely escaped — Arbre TextNode uses ERB::Util.html_escape.
- `html_safe` in active_admin.rb initializer (bell icon) is safe — entirely hardcoded SVG/HTML, no user input.
- `raw(...)` in treasury.rb script block is safe — entirely hardcoded JS with no user data interpolated.
- `open_count` collection_action is protected by ActiveAdmin's authenticate_admin_user! before_action.
- treasury withdraw: address validated with regex and by Starknet::Validations; amount parsed with BigDecimal; shell array form used in Open3 — no injection.
- DO NOT add `:status` or `:winner_id` to `permit_params` in matches.rb. State changes must go through AASM.
- Token#logo_url: always validate as http/https at model level before rendering with image_tag.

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

## Admin RBAC / CanCan Patterns (2026-03-05 audit — BLOCKED, 3 CRITICAL unresolved)
- `register_page` resources (Treasury, Dashboard) do NOT go through CanCan's resource pipeline automatically. Every `page_action` needs explicit `before_action :require_super_admin!` inside a `controller do` block.
- CanCan `ActiveAdmin::CanCanAdapter` auto-calls `authorize!` on standard CRUD only. Custom `member_action` bodies MUST call `authorize! :action_name, resource` as first line — do not rely on adapter alone.
- Menu `if:` lambdas are UI-only — they provide zero backend authorization. Always enforce at both menu and controller/action levels.
- `permit_params` must NEVER include `:status` or state-machine fields for any resource — this was fixed for matches.rb (2026-03-05) but NOT for tournaments.rb. Check all resources.
- `access_denied` must redirect to `new_admin_user_session_path` (always accessible), never to a protected page like `admin_dashboard_path` — redirect loop risk when roles lack Dashboard access.
- CanCan default-deny is not sufficient alone — add explicit `cannot` rules in `define_support_abilities` for sensitive resources as defense-in-depth.
- `batch_action :destroy` is enabled globally (`config.batch_actions = true`) — explicitly disable with `batch_action :destroy, false` on resources that support role should not bulk-delete.
- `action_item` buttons should always have `can?(:action_name, resource)` in their `if:` guard — missing in support_tickets.rb action items.
- Dashboard content (escrow balances, oracle addresses) renders for all roles — wrap sensitive financial data behind `if current_active_admin_user.super_admin?`.
- `AdminUser` resource has no menu `if:` guard of its own — relies on parent Config menu being hidden. Add explicit `if:` on the resource menu entry.

## Treasury Page Security (2026-03-05 audit — FIXED: CRITICAL + MEDIUM applied)
- CRITICAL (FIXED): `page_action :withdraw` executed transfer immediately with no server-side confirmation step. `confirm_withdraw.html.slim` was dead code. Fixed: two-phase flow implemented — Phase 1 validates inputs + stashes pending_withdrawal in session + renders confirmation view; Phase 2 verifies session token + confirm_code before executing transfer.
- HIGH (UNRESOLVED): `Token.find` → error message leaked internal Rails RecordNotFound in flash. Fixed in same commit: switched to `find_by` + nil check; generic flash message; full error logged server-side only.
- MEDIUM (FIXED): No dedicated rate limit on withdraw endpoint. Fixed: `admin/treasury/withdraw` throttled to 3/600s per IP in rack_attack.rb.
- MEDIUM (UNRESOLVED): `e.message` from TransferError echoes starkli stderr into flash — paths, RPC URLs. Mitigated by generic flash message fix above.
- Pattern: confirmation view templates without a corresponding action handler provide ZERO server-side protection. Always verify that safety gates are enforced in the action, not just rendered in the view.
- `session[:pending_withdrawal]` stores token_id, recipient, amount_wei, expires_at (10 min). Phase 2 validates all four fields match AND that the session entry was not tampered.

## Comprehensive Audit (2026-03-13 — BLOCKED, multiple CRITICAL/HIGH unresolved)
- `permit_params :status, :private` in tournaments.rb bypasses AASM (CRITICAL — same class of bug fixed for matches.rb)
- `access_denied` redirects to `admin_dashboard_path` — latent redirect loop + info disclosure (CRITICAL)
- `starknet_address` in `MatchPlayerSerializer` leaks all participant wallet addresses unauthenticated (HIGH)
- `MatchJoinValidator` nil-user guard uses `&.` — banned check silently passes for nil user (HIGH)
- `JwtSecret.key` returns raw `secret_key_base` — JWT and session cookies share same root secret (HIGH — UNRESOLVED from 2026-03-05)
- `contract_match_id.to_i` with no positive-int guard before on-chain settlement (HIGH — UNRESOLVED from 2026-03-05)
- CSP still `report_only: true` — not enforced in production (HIGH — UNRESOLVED since 2026-03-04)
- `logo_url` regex missing `\z` anchor — Brakeman High confidence, validated by this audit (HIGH)
- Support ticket admin `resolve_ticket/close_ticket/reopen_ticket` missing `authorize!` calls (HIGH)
- Missing security headers: X-Content-Type-Options, Referrer-Policy, Permissions-Policy (MEDIUM)
- `URL_RE` regex ReDoS potential — replace with `URI.parse` check (MEDIUM — UNRESOLVED)
- Error messages from `validate_address!`/`validate_url!` echo input into exceptions and DB (MEDIUM — UNRESOLVED)
- `TokenAmountFormatter` Float precision for amounts > 2^53 wei (MEDIUM — UNRESOLVED)
- `InviteCodeGenerator` unbounded retry loop (LOW — UNRESOLVED)
- `FELT_DECIMAL_RE` admits values above Starknet field prime (LOW — UNRESOLVED)
- Turbo Stream `match_#{id}` unauthenticated subscription (LOW — TRACKED)
- No audit log (PaperTrail) on Chain/Token/AdminUser models (LOW)
- No rate limiting on GET /me/matches endpoint family (INFO)
- `STARKLI_PATH` uses HOME env var — risky in containers (INFO — UNRESOLVED)

## Serializer Security Pattern (confirmed 2026-03-13)
- `MatchPlayerSerializer` must NOT include `starknet_address` — this field is now confirmed as exposing wallet addresses to unauthenticated callers via `GET /matches/:id`
- `UserSerializer` legitimately includes `starknet_address` only for the authenticated user's own `/me` endpoint
- When auditing new serializers: always check if `starknet_address`, `nonce`, or `trust_score` appear in serializers used by unauthenticated endpoints

## Brakeman Command Injection Warnings (Open3 — confirmed false positives)
- All three Open3 warnings in contract_reader.rb, token_transfer.rb, transaction_sender.rb are array-form calls, not shell-string interpolation
- Suppress each with `# brakeman:ignore:command-injection` comment once contract_match_id guard is in place
- Real risk is argument injection via unvalidated calldata values, not shell injection

See: security-findings.md for full audit trail.
