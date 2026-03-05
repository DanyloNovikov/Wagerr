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
- 2026-03-05: Support/Live Chat feature spec completed. See support-chat-spec.md for full spec.

## Support Chat Domain Rules (decided 2026-03-05)
- SupportTicket owned by User (via user_id). Linked optionally to Match.
- AdminUser (Devise, email/password) is the support agent — separate from admin? check on User model.
- Tickets have statuses: open → in_progress → resolved → closed. Can reopen: closed → open.
- SupportMessage belongs_to SupportTicket, has sender_type (polymorphic: User or AdminUser).
- Real-time via ActionCable (already configured). User channel scoped to ticket. Admin channel broadcasts to admin panel.
- Banned users CAN open support tickets (they may be appealing the ban).
- No email notifications in MVP — real-time only via ActionCable + Turbo Streams.
- Max 1 open ticket per user at a time (prevents spam; closed/resolved tickets don't count).
