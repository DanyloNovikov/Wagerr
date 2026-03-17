# frozen_string_literal: true

module ApiClients
  class ChessCom < Base
    def initialize(base_url)
      @base_url = base_url
    end

    def player_exists?(username)
      response = connection.get("/pub/player/#{username}")
      response.success?
    end

    def fetch_profile(username)
      response = connection.get("/pub/player/#{username}")
      return nil unless response.success?

      profile = response.body
      stats = fetch_stats(username)

      {
        username: profile["username"],
        avatar: profile["avatar"],
        title: profile["title"],
        country: profile["country"]&.split("/")&.last,
        ratings: extract_ratings(stats)
      }.compact
    end

    def fetch_games(username, year, month)
      path = "/pub/player/#{username}/games/#{year}/#{'%02d' % month}"
      response = connection.get(path)

      return [] unless response.success?

      response.body["games"] || []
    end

    private

    def fetch_stats(username)
      response = connection.get("/pub/player/#{username}/stats")
      response.success? ? response.body : {}
    rescue Faraday::Error
      {}
    end

    def extract_ratings(stats)
      %w[chess_blitz chess_bullet chess_rapid chess_daily].each_with_object({}) do |mode, hash|
        next unless stats[mode]

        key = mode.sub("chess_", "")
        hash[key] = stats[mode]["last"]&.dig("rating")
      end
    end

    def connection
      @connection ||= build_connection(@base_url, {
        "User-Agent" => "StarkZeal/1.0 (wagering platform)"
      })
    end
  end
end
