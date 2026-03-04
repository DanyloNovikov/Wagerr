# Tournaments Feature — Discovery Notes (2026-03-04)

## Status
Discovery questions and preliminary spec produced. Awaiting user answers to 7 critical questions before spec can be finalized.

## Critical Open Questions (unanswered)
1. Tournament format (single-elim, double-elim, round robin, swiss)
2. Allowed player counts (4/8/16/32 or configurable?)
3. Who can create tournaments (any user with trust_score >= threshold? admin only?)
4. Prize pool structure (winner-takes-all, top 3 split, admin-configurable?)
5. No-show / forfeit rule (auto-advance opponent? configurable window in minutes?)
6. Private tournament access mechanism (invite link like match invite_code, or password?)
7. Entry fee vs wager model (flat fee into prize pool, or per-round wager?)

## Key Integration Points Identified
- Each tournament match IS a Match record (existing lifecycle applies)
- Need new Tournament and TournamentParticipant models
- Prize pool = sum of entry fees minus platform fee. Held in escrow per match OR as a single pool?
- Single-pool escrow is architecturally complex — requires new Cairo contract logic.
- Per-round escrow reuses existing wager.cairo but requires wager_amount to equal entry_fee / rounds_possible.
- Bracket advancement must be automated (job after each match settles).
- No-shows that block bracket advancement = critical invariant risk.

## Scope Risks Flagged
- "Tournament mode" is 10–15 distinct features. Must be split across at least 2 iterations.
- Smart contract for pooled prize is XL effort and introduces new audit surface.
- Recommendation: MVP uses per-match escrow (reuses existing contract), winner of each round gets 2x wager, final winner gets the accumulated prize — OR flat entry fee pooled off-chain in an admin-controlled wallet until contract is ready.
