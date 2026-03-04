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

## Key File Paths
- `app/views/matches/show.html.slim` — match detail page, no wrapper div around partial
- `app/views/matches/_match_content.html.slim` — partial owns `#match_content` id, also mounts `match-privacy` controller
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
