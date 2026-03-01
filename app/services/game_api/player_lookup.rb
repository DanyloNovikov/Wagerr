# frozen_string_literal: true

class GameApi::PlayerLookup
  class PlayerNotFound < StandardError; end

  def initialize(game)
    @game = game
    @provider = game.provider
  end

  def exists?(in_game_name)
    return true unless @provider&.active?

    case @provider.provider_type
    when "chess_com"
      check_chess_com(in_game_name)
    when "supercell"
      check_supercell(in_game_name)
    else
      true
    end
  rescue Faraday::Error => e
    Rails.logger.warn("[PlayerLookup] API error for '#{in_game_name}': #{e.message}")
    true # Don't block match creation on API failures
  end

  private

  def check_chess_com(username)
    client = ApiClients::ChessCom.new(@provider.base_url)
    client.player_exists?(username.downcase.strip)
  end

  def check_supercell(player_tag)
    tag = player_tag.strip.upcase
    tag = "##{tag}" unless tag.start_with?("#")
    client = ApiClients::Supercell.new(@provider.base_url, @provider.api_key)
    client.player_exists?(tag)
  end
end
