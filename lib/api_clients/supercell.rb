# frozen_string_literal: true

module ApiClients
  class Supercell < Base
    class ApiError < StandardError; end

    def self.normalize_tag(tag)
      SupercellTag.normalize(tag)
    end

    def initialize(api_url, api_key)
      @api_url = api_url
      @api_key = api_key
    end

    def player_exists?(player_tag)
      response = connection.get(player_path(player_tag))
      raise Faraday::TooManyRequestsError if response.status == 429

      response.success?
    rescue URI::InvalidURIError
      false
    end

    def fetch_profile(player_tag)
      response = connection.get(player_path(player_tag))
      raise Faraday::TooManyRequestsError if response.status == 429
      return nil unless response.success?

      data = response.body
      {
        name: data["name"],
        tag: data["tag"],
        trophies: data["trophies"],
        best_trophies: data["bestTrophies"] || data["highestTrophies"],
        exp_level: data["expLevel"],
        wins: data["wins"],
        losses: data["losses"],
        battle_count: data["battleCount"],
        clan_name: data.dig("clan", "name") || data.dig("club", "name"),
        arena: data.dig("arena", "name"),
        solo_victories: data["soloVictories"],
        duo_victories: data["duoVictories"],
        three_vs_three_victories: data["3vs3Victories"]
      }.compact
    rescue URI::InvalidURIError
      nil
    end

    def fetch_battlelog(player_tag)
      response = connection.get("#{player_path(player_tag)}/battlelog")
      raise Faraday::TooManyRequestsError if response.status == 429

      unless response.success?
        raise ApiError, "Supercell API error: #{response.status} — #{response.body}"
      end

      body = response.body
      body.is_a?(Array) ? body : (body["items"] || body)
    end

    # Diagnostic: test connectivity and check rate limit headers.
    # Returns { ok:, status:, rate_limit:, rate_remaining:, error: }
    def healthy?
      response = connection.get("locations")
      {
        ok: response.success?,
        status: response.status,
        rate_limit: response.headers["x-ratelimit-limit"],
        rate_remaining: response.headers["x-ratelimit-remaining"]
      }
    rescue Faraday::Error => e
      { ok: false, status: nil, error: e.message }
    end

    private

    def player_path(player_tag)
      "players/%23#{SupercellTag.url_encode(player_tag)}"
    end

    def connection
      @connection ||= build_connection(@api_url, {
        "Authorization" => "Bearer #{@api_key}",
        "Accept" => "application/json"
      })
    end
  end
end
