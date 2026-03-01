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

    def fetch_games(username, year, month)
      path = "/pub/player/#{username}/games/#{year}/#{'%02d' % month}"
      response = connection.get(path)

      return [] unless response.success?

      response.body["games"] || []
    end

    private

    def connection
      @connection ||= build_connection(@base_url, {
        "User-Agent" => "StarkZeal/1.0 (wagering platform)"
      })
    end
  end
end
