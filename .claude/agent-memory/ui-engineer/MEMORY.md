# UI Engineer Memory — StarkZeal

## Stack Confirmed
- Rails 8.1.2, Slim templates (NEVER ERB), Tailwind v4, Stimulus 3, Hotwire
- Importmap (no bundler) — controllers in app/javascript/controllers/
- All controllers auto-registered via eagerLoadControllersFrom in index.js

## Design Tokens (CSS Variables)
- `--bg-darkest: #0F0D15`, `--bg-tertiary: #1A1726`, `--bg-secondary: #252233`
- `--purple: #8B5CF6`, `--purple-light: #A78BFA`, `--purple-muted: rgba(139,92,246,0.15)`
- `--text-normal: #F2F0F7`, `--text-secondary: #DDD8E8`, `--text-muted: #9E95B5`, `--text-faint: #6B6284`
- `--green: #23A55A`, `--red: #DA373C`, `--yellow: #F0B232`, `--orange: #E67E22`
- `--gradient-purple: linear-gradient(135deg, #7C3AED, #A855F7)`
- `--radius-md: 8px`, `--radius-lg: 12px`, `--radius-full: 9999px`

## CSS Component Classes (in application.css)
- `.btn-primary` — purple gradient button
- `.btn-ghost` — transparent, purple-light text
- `.btn-secondary` — bg-active with purple border
- `.btn-danger` — red solid background
- `.btn-danger-soft` — translucent red (cancel/surrender actions in match panels)
- `.btn-preset` — purple-muted quick-pick amount button (wager/fee forms)
- `.surface` — blurred bg + subtle purple border (cards, panels)
- `.surface-inset` — bg-darkest + purple border (summary boxes in forms)
- `.surface-highlight` — purple-tinted bg with stronger 0.2 opacity border (invite links, featured panels)
- `.surface-rules` — subtle rules/info panel (game rules display). Add padding separately.
- `.surface-success` — green-bordered surface (winner announcement, confirmation panels)
- `.match-card` — block link card with hover glow
- `.filter-pill-active` / `.filter-pill-inactive` — game filter pills
- `.radio-card` / `.radio-card-currency` — radio input cards
- `.input-field` — styled text input
- `.lobby-glass-panel` — used for empty states
- `.status-waiting/matched/pending/verified/settled/disputed/cancelled` — match statuses
- `.status-registration/locked/in-progress/completed` — tournament statuses
- `.badge` — purple pill badge (also used for BYE labels in bracket)
- `.badge-private` — lock icon + "Private" pill (matches and tournaments)
- `.field-error` — animated error message
- `.toggle-row` — flex row wrapping a toggle switch + label text in forms
- `.clipboard-row` — dark clickable row for copyable invite URLs
- `.stat-tile` — info tile with `padding:12px 16px` (stats grid in tournament show)
- `.participant-card` — player row in participants grid (flex, justified)
- `.notice-success` — green confirmation row (registered, verified)
- `.bracket-round-header` — round label badge in tournament bracket
- `.bracket-divider` — 1px separator between players in bracket slot
- `.bracket-connector` — 32px horizontal line connecting bracket rounds

## Lobby Pattern (matches/tournaments)
- turbo_stream_from at top of page
- `.max-w-6xl.mx-auto.px-4.py-8` page wrapper with `data-controller="lobby-grid"`
- Header: title + subtitle div, Create button (flex-col on mobile, flex-row sm+)
- Game filter pills row: `.flex.items-center.gap-2.mb-6.overflow-x-auto.pb-1`
- Grid: `#[name]_list.grid.grid-cols-1.sm:grid-cols-2.lg:grid-cols-3.gap-3`
- Cards rendered with `render "[resource]/[resource]_card", [resource]: [resource]`
- Infinite scroll sentinel: `div#[name]_sentinel` with `data-controller="infinite-scroll"`
  - Pass `data-infinite-scroll-grid-id-value` and `data-infinite-scroll-card-prefix-value`
- Empty state: `.lobby-glass-panel.text-center.py-20` with `data-[controller]-target="empty"`
  - `.hidden` class added inline if collection.any?

## Card Pattern
- `link_to [resource]_path(r), id: dom_id(r), class: "match-card"` as outer element
- Top row: game badge (purple-light) + status badge (status-* class)
- Prominent display: wager/fee amount in text-xl font-bold
- Info rows in `.space-y-2`
- Bottom row: creator/player info, separated by `border-top:1px solid rgba(139,92,246,0.1)`

## Status Badge Pattern
- `span class="text-xs font-medium px-2 py-0.5 rounded-[var(--radius-full)] #{status_class_helper(status)}"`
- Match statuses: matches_helper.rb → `match_status_class(status)`
- Tournament statuses: tournaments_helper.rb → `tournament_status_class(status)`

## Form Pattern (Create Match / Create Tournament)
- Page: auth-gate controller wrapping unauthenticated/authenticated targets
- Form: `.surface.p-6 data-controller="create-[resource]"`
- Fields wrapped in `div data-field="[field_name]"` for error targeting
- Game radios: `input.hidden.peer type="radio" ... data-create-[x]-target="gameRadio"`
  - `.radio-card` div follows (peer:checked styles apply)
- Rules display: `div.surface-rules.mt-3.px-4.py-3 data-create-[x]-target="rulesDisplay" class="hidden"`
- Currency radios + `.radio-card-currency`
- Amount input: `.input-field` with absolute currency suffix span
- Presets: `.flex.items-center.gap-2.mt-3` with `button.btn-preset` buttons
- Toggle: `label.toggle-row` wrapping `.sr-only.peer` checkbox + styled div + sliding dot div
- Summary: `.surface-inset.p-4` (border already in class) with fee/winnings rows
- Submit: `button.w-full.btn-primary.py-3`
- Status: `.hidden.text-center.text-sm data-create-[x]-target="status"`

## Create Match Controller Pattern (create_match_controller.js)
- Two-step: POST /[resource]/validate → then POST /[resource]
- `CURRENCY_PRESETS` const for STRK/USDC/ETH preset amounts
- `FIELD_MAP` maps field names to DOM targets/selectors for error display
- `fetchPrices()` → GET /prices for USD conversions
- `handleFieldErrors(errors)` — inline red border + `.field-error` badge per field
- `showStatus(message, type)` — styled status bar (error/success/loading)
- On success: `Turbo.visit('/[resource]/[id]')` after 800ms

## Stimulus Controller Conventions
- File: `app/javascript/controllers/[name]_controller.js`
- DOM attr: `data-controller="[name]"` (kebab-case from snake_case)
- Targets: `data-[controller]-target="[targetName]"`
- Values: `data-[controller]-[value-name]-value="..."`
- Actions: `data-action="[controller]#[method]"`

## Real-time (Turbo)
- `turbo_stream_from "tournaments_lobby"` for lobby broadcast
- `turbo_stream_from "tournament_#{@tournament.id}"` for show page
- `dom_id(tournament)` always used for card element IDs
- Turbo stream view at `[resource]/index.turbo_stream.slim`

## Helpers Location
- `app/helpers/matches_helper.rb` — `match_status_class(status)`
- `app/helpers/tournaments_helper.rb` — `tournament_status_class(status)`, `round_slot_gap(total_rounds, round)`
- All helpers auto-available in all views (Rails default)

## Inline Style Pattern
- CSS vars used inline: `style="color:var(--text-normal)"` NOT Tailwind color classes
- Complex conditionals in style: `style="color:#{condition ? 'var(--x)' : 'var(--y)'}"`
- Tailwind used for layout/spacing, CSS vars for colors/effects

## Routes Pattern
- `get "create-tournament", to: "pages#create_tournament", as: :create_tournament`
- Tournament routes: resources :tournaments with validate (collection), register/cancel (member)
- Private invite: `get "tournament-invite/:code", to: "tournaments#show_by_invite", as: :tournament_invite`

## Key Files Modified in Tournament Feature
- `app/views/tournaments/index.html.slim` — full rewrite
- `app/views/tournaments/_tournament_card.html.slim` — full rewrite
- `app/views/tournaments/show.html.slim` — full rewrite
- `app/views/tournaments/_bracket.html.slim` — full rewrite
- `app/views/tournaments/index.turbo_stream.slim` — new
- `app/views/pages/create_tournament.html.slim` — new
- `app/views/pages/_create_tournament_form.html.slim` — new
- `app/views/shared/_navbar.html.slim` — added Tournaments link
- `app/helpers/tournaments_helper.rb` — new
- `app/javascript/controllers/create_tournament_controller.js` — new
- `app/javascript/controllers/tournament_register_controller.js` — new
- `app/javascript/controllers/tournament_lobby_grid_controller.js` — new
- `app/javascript/controllers/infinite_scroll_controller.js` — updated (gridId/cardPrefix values)
- `app/assets/tailwind/application.css` — tournament bracket CSS added
- `config/routes.rb` — create_tournament route added
- `app/controllers/pages_controller.rb` — create_tournament action added
