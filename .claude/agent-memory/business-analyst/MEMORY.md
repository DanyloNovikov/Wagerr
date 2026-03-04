# Business Analyst Agent Memory — StarkZeal

## Project Snapshot
- Platform: 1v1 competitive wagering on Starknet (Chess.com, Clash Royale, Brawl Stars)
- Stack: Rails 8.1.2, PostgreSQL, Solid Queue, Hotwire/Turbo Streams, AASM, JWT (wallet-based)
- Auth: Starknet wallet → JWT. No passwords. `admin?` is config-based (credentials[:admin][:addresses]).
- Commission: 3.5% per match (commission_rate on Match model)
- Trust score: 0–100, starts at 100. Below 30 = cannot create match. Below 10 = auto-banned.

## Match Lifecycle (AASM)
waiting → pending_deposits → matched → pending_verification → verified → settled
Branches: forfeit → verified → settled; disputed → verified/settled; cancelled (from waiting/pending_deposits/disputed)

## Key Domain Rules
- Match visibility: private boolean on Match. Open lobby = waiting + not private + creator deposited.
- Wager stored as wei string (not decimal). Token model holds decimals for display conversion.
- Match players: roles are "creator" and "challenger" only. MatchPlayer has in_game_name, deposited, deposit_tx_hash, profile_data (jsonb).
- can_create_match? requires trust_score >= 30 and not banned.
- admin? = starknet_address in credentials[:admin][:addresses] list (no DB role flag).

## Active Sessions / Feature Analysis
- 2026-03-04: Tournaments feature discovery in progress. See tournaments-discovery.md for questions and preliminary spec.
