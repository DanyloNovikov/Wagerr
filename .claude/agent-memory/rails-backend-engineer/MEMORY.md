# Rails Backend Engineer — Agent Memory

## Auth Layer

- `app/services/auth/signature_verifier.rb` — MVP stub with explicit `NotImplementedError` guard in production.
  Starknet felt values must match `/\A0x0*[0-9a-f]{1,63}\z/i` and must not be the zero felt.
  ArgentX: `[r, s]`; Braavos: `[sig_type, r, s, ...]` — candidate pairs checked at indices 0/1 and 1/2.
  See `patterns.md` for details on the felt format rationale.

## Key Architectural Decisions

- Service objects under `app/services/` with `Module::VerbNoun` naming, single `call` public method.
- Jobs enqueued from services, never from controllers.
- All JSON rendered via serializers in `app/serializers/` — never `render json: @model`.
- Turbo Stream targets use `dom_id(match)`.
- JWT auth via `JwtAuthenticatable` concern; token stored in localStorage as `starkzeal_token`.
