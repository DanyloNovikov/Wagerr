# frozen_string_literal: true

module ApiClients
  class Supercell < Base
    class ApiError < StandardError; end

    def initialize(api_url, api_key)
      @api_url = api_url
      @api_key = api_key
    end

    def player_exists?(player_tag)
      encoded_tag = player_tag.sub("#", "%23")
      response = connection.get("/players/#{encoded_tag}")
      response.success?
    end

    def fetch_battlelog(player_tag)
      encoded_tag = player_tag.sub("#", "%23")
      path = "/players/#{encoded_tag}/battlelog"
      response = connection.get(path)

      unless response.success?
        raise ApiError, "Supercell API error: #{response.status} — #{response.body}"
      end

      body = response.body
      body.is_a?(Array) ? body : (body["items"] || body)
    end

    private

    def connection
      @connection ||= build_connection(@api_url, {
        "Authorization" => "Bearer #{@api_key}",
        "Accept" => "application/json"
      })
    end
  end
end
