# Support Chat Feature — Full Spec
Date: 2026-03-05

## Key decisions recorded here for future reference
- AdminUser (Devise) is support agent identity. No new role model needed.
- Polymorphic sender on SupportMessage covers User and AdminUser in one column pair.
- Max 1 open ticket per user prevents flood scenarios.
- Banned users allowed to open tickets (ban appeal use case).
- ActionCable scoping: user subscribes to their ticket channel only. Admin subscribes to a global support channel to see new messages across all tickets.
- Match link is optional on ticket — useful for "my deposit is stuck" type reports.
- MVP excludes: file attachments, canned responses, ticket assignment to specific admin, SLA timers, email notifications, CSAT rating.
- Complexity estimate: L (3–5 days) for backend + ActionCable + admin panel integration.
