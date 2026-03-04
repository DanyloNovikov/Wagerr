# frozen_string_literal: true

module ApiClients
  class Supercell < Base
    class ApiError < StandardError; end

    def initialize(api_url, api_key)
      @api_url = api_url
      @api_key = api_key
    end

    def player_exists?(player_tag)
      encoded_tag = URI.encode_uri_component(player_tag.delete_prefix("#"))
      response = connection.get("players/%23#{encoded_tag}")
      response.success?
    rescue URI::InvalidURIError
      false
    end

    def fetch_profile(player_tag)
      encoded_tag = URI.encode_uri_component(player_tag.delete_prefix("#"))
      response = connection.get("players/%23#{encoded_tag}")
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
      encoded_tag = URI.encode_uri_component(player_tag.delete_prefix("#"))
      path = "players/%23#{encoded_tag}/battlelog"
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
