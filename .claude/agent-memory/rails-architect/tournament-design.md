# Tournament Architecture Design Notes

## Key Design Decisions

### Bracket storage: adjacency list on TournamentMatch
- `next_match_id` on each TournamentMatch points to the match winner advances into
- Simple, query-friendly, avoids nested set complexity
- Bye slots: position is filled with bye=true, winner auto-advances

### Prize pool model selection
- Model A (per-match wager): Uses existing wager.cairo. Each match settles independently. Entry = wager per round.
- Model B (pooled): Single entry deposit. MVP stores prize_pool_wei on Tournament. Winner claims at end via new contract method. For true MVP, can simulate with manual payouts but needs contract work.

### Tournament status AASM
draft -> registration -> locked -> in_progress -> completed | cancelled

### Round advancement
- TournamentAdvancementJob triggered after each match settles
- Checks if all matches in current_round are complete
- If yes, generates next round matches (pairing winners)
- Broadcasts bracket update

### Bye handling
- Round 1 only, at bracket generation time
- Byes fill bottom of bracket to reach next power of 2
- TournamentMatch with bye=true auto-sets winner_user_id and advances immediately

### Critical: match_id foreign key on TournamentMatch
- TournamentMatch has match_id (nullable until round starts)
- Match is created when both slots are filled (both players known)
- This means rounds are "lazy" — matches only exist when players are assigned

## Files to create (in order)
1. migrations (5 total)
2. Tournament model (AASM)
3. TournamentParticipant model
4. TournamentMatch model
5. Tournaments::Creator service
6. Tournaments::Registrar service
7. Tournaments::BracketGenerator service
8. Tournaments::AdvancementEngine service
9. TournamentAdvancementJob
10. TournamentsController
11. TournamentSerializer, TournamentMatchSerializer
12. TournamentCreationValidator
13. Turbo broadcast concern on Tournament
