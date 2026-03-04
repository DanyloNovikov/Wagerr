# Security Findings Audit Trail

## 2026-03-04 — Private Matches Feature

### Files audited
- app/models/match.rb
- app/services/matches/creator.rb
- app/controllers/matches_controller.rb
- config/routes.rb
- app/models/concerns/lobby_broadcastable.rb
- app/views/matches/_match_content.html.slim
- app/serializers/match_serializer.rb
- db/schema.rb
- app/validators/match_join_validator.rb (confirm no private-match check)
- app/services/matches/canceller.rb (confirmed creator-only authorization)
- app/services/matches/joiner.rb (no private-match invite-code check — separate finding)
- config/initializers/content_security_policy.rb
- config/initializers/filter_parameter_logging.rb

### Findings summary: 1 HIGH, 2 MEDIUM, 3 LOW, 2 INFO
Block: YES (one HIGH)

### F1 — HIGH — invite_code exposed to all callers via MatchSerializer
Fixed in app/serializers/match_serializer.rb: viewer keyword arg, viewer_is_participant? gate.
Fixed in app/controllers/matches_controller.rb: all MatchSerializer instantiations pass viewer: current_jwt_user.

### F2 — MEDIUM — show_by_invite accepts any string as code, no format guard
Fixed in app/controllers/matches_controller.rb: /\A[A-Z0-9]{8}\z/ guard before DB query.

### F3 — MEDIUM — No rate limiting on invite code endpoint (brute-force)
Fixed: created config/initializers/rack_attack.rb with invite/lookup throttle 20/60s.

### F4 — LOW — show_by_invite did not scope to private: true
Fixed in app/controllers/matches_controller.rb: find_by!(invite_code: code, private: true).

### F5 — LOW — private param passed with || false missing after linter removed it
Fixed in app/controllers/matches_controller.rb: restored || false.

### F6 — LOW — CSP in report-only mode
Not fixed (product decision). Tracked in MEMORY.md.

### F7 — INFO — Joiner does not verify invite_code when joining a private match
Noted: any authenticated user who knows a private match's numeric ID can POST /matches/:id/join
without the invite code. The invite link shares the code for convenience but is not enforced
on join. Flagged for product decision — not fixed in this audit.

### F8 — INFO — Turbo Stream channel "match_#{id}" is not auth-gated
Unauthenticated users can subscribe to any match's real-time stream by guessing the match ID.
Stream content includes match state updates and player info. Flagged for future fix using
ActionCable signed stream names.

---

## 2026-03-04 — Tournaments Feature

### Files audited
- app/controllers/tournaments_controller.rb
- app/services/tournaments/creator.rb
- app/services/tournaments/registrar.rb
- app/services/tournaments/canceller.rb
- app/services/tournaments/bracket_generator.rb
- app/services/tournaments/match_factory.rb
- app/services/tournaments/advancement_engine.rb
- app/validators/tournament_creation_validator.rb
- app/validators/tournament_registration_validator.rb
- app/models/tournament.rb
- app/models/tournament_participant.rb
- app/serializers/tournament_serializer.rb
- app/serializers/tournament_participant_serializer.rb
- app/jobs/lock_tournament_job.rb
- config/routes.rb
- db/migrate/20260304210000_create_tournaments.rb
- config/initializers/rack_attack.rb (cross-checked for coverage)

### Findings summary: 3 CRITICAL, 4 HIGH, 4 MEDIUM, 3 LOW, 1 INFO
Block: YES (3 CRITICAL, 4 HIGH)

### F1 — CRITICAL — Race condition: capacity check before row lock allows over-registration
TournamentRegistrationValidator runs full?/registration?/duplicate checks before transaction.
Row lock acquired in Registrar only after validation passes. Fix: re-check inside transaction under lock.
Files: app/services/tournaments/registrar.rb, app/validators/tournament_registration_validator.rb

### F2 — CRITICAL — Unauthenticated show IDOR + starknet_address leak in TournamentParticipantSerializer
show not in AUTH_ACTIONS; TournamentParticipantSerializer emits starknet_address unconditionally.
Any anonymous user can enumerate all tournament participant wallet addresses by sequential ID.
Fix: add show to AUTH_ACTIONS; remove starknet_address from serializer.

### F3 — CRITICAL — Nil-user passthrough via &. guards in validators
p[:user]&.banned? / p[:user]&.can_create_match? silently pass when user is nil.
If auth misconfigured, nil user would be treated as valid for all security gates.
Fix: explicit nil check before all security-gate predicates.

### F4 — HIGH — Private tournament accessible by ID without invite code
show action has no gate for private: true — any authenticated user can view by integer ID.
Fix: check creator or participant membership before rendering private tournaments.

### F5 — HIGH — /tournament-invite/:code route is unthrottled (Rack::Attack miss)
invite/lookup throttle only matches /invite/ prefix, not /tournament-invite/ prefix.
Tournament invite codes fully brute-forceable with no rate limiting.
Fix: extend throttle pattern to cover /tournament-invite/ path.

### F6 — HIGH — AdvancementEngine accepts winner_participant without verifying match membership
No check that winner_participant.id is player1 or player2 in the tournament_match.
Could award prize to wrong participant if service called with bad data.
Fix: guard that winner_participant_id is in [player1_participant_id, player2_participant_id].

### F7 — HIGH — generate_unique_invite_code cross-checks Match model (TOCTOU + hidden dependency)
Tournament code generation queries Match.exists? creating a cross-model coupling.
Uniqueness enforced by DB index on tournaments only — cross-table check is racy and ineffective.
Fix: remove Match.exists? check; rely on tournament's own unique index + rescue/retry.

### F8 — MEDIUM — Cursor pagination &.to_i in where() — silent failure on invalid cursors
params[:cursor].to_i returns 0 for non-numeric — produces WHERE id < 0, silently empty.
Parameterized query prevents injection but silent failure aids enumeration.
Fix: validate cursor > 0 before using in query.

### F9 — MEDIUM — starknet_address in TournamentParticipantSerializer (also covered under F2)
Wallet addresses emitted in all participant list contexts including bracket view.
Any viewer of a tournament bracket receives all participants' wallet addresses.
Fix: remove starknet_address from TournamentParticipantSerializer entirely.

### F10 — MEDIUM — LockTournamentJob not idempotent; can be enqueued multiple times
Concurrent final registrations both trigger LockTournamentJob; double execution raises
AASM::InvalidTransition on lock_bracket!; retry_on may leave tournament stuck in registration.
Fix: use advisory lock or SELECT FOR UPDATE in job before state transition.

### F11 — MEDIUM — show_by_invite unauthenticated with large participant roster
32 participant wallet addresses accessible to anyone with a code; qualitatively different risk
from the 2-player match case. Prerequisite: fix F9 to remove starknet_address.

### F12 — MEDIUM — MatchFactory does not verify participant tournament membership
p1/p2 fetched from tournament_match associations but no guard that they belong to @tournament.
Fix: raise unless both participant.tournament_id == @tournament.id.

### F13 — LOW — commission_rate model validator range too permissive (0-100)
Any value in range accepted; hardcoded to 3.5 in Creator but no enforcement at model level.
Fix: lock commission_rate to platform constant at model validator level.

### F14 — LOW — set_tournament overridden by show action body (dead before_action)
set_tournament runs for :show then @tournament is replaced inline. Future security checks
in set_tournament will be bypassed for show. Fix: remove show from set_tournament filter.

### F15 — LOW — in_game_name no format validation, accepts Unicode/control chars
Validator only checks presence and length. Fix: add format regex matching game's allowed charset.

### F16 — INFO — tournament_#{id} Turbo Stream not auth-gated for private tournaments
Same pattern as match_#{id}. Private tournament bracket broadcasts over guessable stream name.
Tracked for future fix with ActionCable signed streams.
