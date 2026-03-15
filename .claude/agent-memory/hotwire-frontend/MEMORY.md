# Hotwire Frontend Agent Memory

## Turbo Stream Conventions
- Match detail stream: `turbo_stream_from "match_#{@match.id}"` in show view
- Lobby streams: `turbo_stream_from "lobby"` and `"lobby_game_#{slug}"`
- `dom_id(match)` used on all Turbo Stream targets
- **CRITICAL**: When a partial is the target of `broadcast_replace_to`, the root element of the partial must carry the `id` attribute (e.g., `#match_content`). The wrapper in the parent view must NOT duplicate the id — the partial owns it. See `_match_content.html.slim`.

## Stimulus Controller Patterns
- Controllers auto-registered via `eagerLoadControllersFrom` in `app/javascript/controllers/index.js`
- All event listeners on `window` must store bound references in `connect()` and remove them by reference in `disconnect()` (never `() =>` arrow functions in removeEventListener)
- `this.dispatch("event-name")` replaces all `document.querySelector(...).click()` patterns for cross-controller communication
- `setTimeout` handles stored in `this._timerName` and cleared in `disconnect()` via `clearTimeout`
- `addEventListener` on DOM elements stored as `this._handlerName` and removed in `disconnect()`

## XSS / Security Patterns
- All server-sourced strings inserted via `innerHTML` must be escaped with an `escape(str)` helper method
- The `escape(str)` pattern (create div, set textContent, return innerHTML) is already in `my_matches_controller.js` and `profile_controller.js` — copy from there

## Helper Conventions
- `app/helpers/matches_helper.rb` contains `match_status_class(status)` — use this instead of inline status_class hash in Slim partials
- `MatchesHelper::STATUS_CLASSES` is the canonical status → CSS class mapping

## Match Privacy
- `match_privacy_controller.js` hides `.match-private` elements from non-participants
- Reads participant addresses from `data-match-privacy-addresses-value` (JSON array)
- Uses `MutationObserver` to re-apply privacy after Turbo Stream updates
- Controller is mounted on `#match_content` root element of `_match_content.html.slim`

## Infinite Scroll
- `infinite_scroll_controller.js` uses IntersectionObserver on sentinel element
- Observer is disconnected before fetch and re-observed after (both success and error paths)

## Turbo Drive
- `window.location.reload()` is banned — use `Turbo.visit(window.location.href, { action: "replace" })` instead
- `window.location.href = url` is also banned — use `Turbo.visit(url)` for all navigation post-action

## Tailwind Peer-Checked Toggle Pattern
- The checkbox `peer` and its styled siblings must be in the same parent `.relative` div
- **Critical:** Siblings that use `peer-checked:` variants must NOT have inline `style=` overriding the same property — inline styles win over Tailwind classes regardless of check state
- Correct pattern: use Tailwind arbitrary value classes for the unchecked state (e.g., `bg-[rgba(139,92,246,0.2)]`) and `peer-checked:bg-[var(--purple)]` for the checked state — no `style=` on those elements
- The radio-card pattern uses raw CSS (`.peer:checked ~ .radio-card` in `app/assets/tailwind/application.css`) rather than Tailwind variants — do not mix approaches

## Partials Used in broadcast_replace_to
- Never use `request.base_url` or `request.*` in partials that are targets of ActionCable broadcasts — `request` is not available in that context and raises `ActionView::Template::Error`
- Use `*_url` route helpers instead (e.g., `match_invite_url(code: match.invite_code)`) — these work in both request and broadcast contexts if `default_url_options` is configured
- Invite route: `match_invite_path/url(code: match.invite_code)` → `GET /invite/:code`

## Accessibility
- Emoji rendered as text via HTML entities (e.g., `&#x1F512;`) should have `aria-hidden="true"` on their wrapping span so screen readers don't announce them redundantly

## Mobile Menu
- `mobile_menu_controller.js` — hamburger toggle on navbar, targets: `drawer`, `hamburger`, `openIcon`, `closeIcon`
- Drawer uses `mobile-menu--hidden` / `mobile-menu--visible` CSS classes (defined in `application.css`) for slide-down animation
- Outside-click listener is on `document` with `capture: true` — allows intercepting clicks before Turbo processes them
- Body scroll is locked (`overflow: hidden`) while drawer is open, restored on close
- `closeOnNavigate` action on each link closes the menu before Turbo Drive navigates away
- `document.addEventListener("click", ..., true)` (capture phase) used for outside-click — must pass same `true` flag to `removeEventListener`

## Admin Sprockets JS Pattern
- Admin JS lives in `app/assets/javascripts/` and is registered via `config.register_javascript "filename.js"` in `config/initializers/active_admin.rb`
- Admin pages cannot use ESM imports — no `import` statements, no importmap. Use `var`/IIFE style.
- To subscribe to ActionCable from admin JS, speak the wire protocol directly over a plain `WebSocket` — no `@rails/actioncable` dependency needed. Steps: `onopen` → send `{ command: "subscribe", identifier: JSON.stringify({ channel: "ChannelName" }) }`; `onmessage` → parse JSON, check `msg.message`.
- Resolve cable URL from `<meta name="action-cable-url">` (inserted by `action_cable_meta_tag`), fall back to `"/cable"`.
- `SupportAdminChannel` broadcasts to `"support_admin"` — already used for support ticket events. Disputed match events also broadcast to this same channel with `type: "disputed_match"`.
- The `escape(str)` XSS helper (div + textContent + innerHTML) must be defined at IIFE scope (outside `DOMContentLoaded`) when used in admin JS — functions inside `DOMContentLoaded` can't reference it otherwise.

## Match Notification Stimulus Controller
- `match_notification_controller.js` — listens for Turbo Stream status changes on the match detail page
- Mounted on `#match_content` alongside `match-privacy` (both in `data-controller` on the root element)
- Uses a `statusBadge` target (a wrapping `<span>` around `_status_badge` partial) + MutationObserver to detect text changes
- Values: `status` (initial status), `matchId` (for notification tag), `game` (for notification body)
- Two MutationObservers: one on the badge subtree for text changes, one on the root element to re-attach badge observer after Turbo Stream replaces children
- `_clearTitleFlash` stored as instance property and called in `disconnect()` to stop title flashing

## Key File Paths
- `app/views/matches/show.html.slim` — match detail page, no wrapper div around partial
- `app/views/matches/_match_content.html.slim` — partial owns `#match_content` id, mounts `match-privacy` AND `match-notification` controllers
- `app/views/matches/_match_card.html.slim` — lobby card, uses `match_status_class` helper
- `app/helpers/matches_helper.rb` — `match_status_class(status)` helper
- `app/javascript/controllers/match_privacy_controller.js` — privacy enforcement on match detail
- `app/javascript/controllers/auth_gate_controller.js` — auth-gated UI toggle
- `app/javascript/controllers/match_join_controller.js` — join + deposit flow
- `app/javascript/controllers/deposit_controller.js` — standalone deposit for pending deposits
- `app/javascript/controllers/create_match_controller.js` — match creation form
- `app/javascript/controllers/infinite_scroll_controller.js` — lobby pagination
- `app/javascript/controllers/profile_controller.js` — profile page data + editing
- `app/javascript/controllers/my_matches_controller.js` — my matches page with client-side filtering
