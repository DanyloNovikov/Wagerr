# frozen_string_literal: true

# Rack::Attack rate-limiting and blocklist configuration.
# See https://github.com/rack/rack-attack for full documentation.

class Rack::Attack
  # ---------------------------------------------------------------------------
  # Throttles
  # ---------------------------------------------------------------------------

  # Admin login — 5 attempts per 30 seconds per IP to block credential-stuffing.
  throttle("admin/login", limit: 5, period: 30) do |req|
    req.ip if req.path == "/admin/sign_in" && req.post?
  end

  # Treasury withdrawals — 3 attempts per 10 minutes per IP.
  # Irreversible on-chain transfers; throttle aggressively regardless of auth state.
  throttle("admin/treasury/withdraw", limit: 3, period: 600) do |req|
    req.ip if req.path == "/admin/treasury/withdraw" && req.post?
  end

  # Auth: nonce request — limit wallet enumeration.
  throttle("auth/nonce", limit: 10, period: 60) do |req|
    req.ip if req.path == "/auth/nonce" && req.post?
  end

  # Auth: verify (JWT issuance) — 5 attempts per 20 seconds per IP.
  throttle("auth/verify", limit: 5, period: 20) do |req|
    req.ip if req.path == "/auth/verify" && req.post?
  end

  # Match creation — 3 per minute per IP.
  throttle("matches/create", limit: 3, period: 60) do |req|
    req.ip if req.path == "/matches" && req.post?
  end

  # Invite-code lookups — 20 per minute per IP.
  # This throttle is the primary defence against brute-forcing 8-char codes.
  throttle("invite/lookup", limit: 20, period: 60) do |req|
    req.ip if (req.path.start_with?("/invite/") || req.path.start_with?("/tournament-invite/")) && req.get?
  end

  # Authenticated read endpoints — 60 per minute per IP.
  throttle("api/me_reads", limit: 60, period: 60) do |req|
    req.ip if req.path.start_with?("/me") && req.get?
  end

  # General API write throttle — 60 requests per minute per IP.
  throttle("api/writes", limit: 60, period: 60) do |req|
    req.ip if req.post? || req.patch? || req.put? || req.delete?
  end

  # ---------------------------------------------------------------------------
  # Blocklist response
  # ---------------------------------------------------------------------------

  self.throttled_responder = lambda do |env|
    retry_after = (env["rack.attack.match_data"] || {})[:period]
    [
      429,
      {
        "Content-Type" => "application/json",
        "Retry-After"  => retry_after.to_s
      },
      [ { error: "Too many requests. Please slow down.", retry_after: retry_after }.to_json ]
    ]
  end
end
