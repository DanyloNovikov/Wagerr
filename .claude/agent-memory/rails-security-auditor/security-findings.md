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
