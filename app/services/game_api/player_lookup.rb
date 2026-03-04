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

  def fetch_profile(in_game_name)
    return nil unless @provider&.active?

    case @provider.provider_type
    when "chess_com"
      chess_com_client.fetch_profile(in_game_name.downcase.strip)
    when "supercell"
      tag = in_game_name.strip.upcase
      tag = "##{tag}" unless tag.start_with?("#")
      supercell_client.fetch_profile(tag)
    end
  rescue Faraday::Error => e
    Rails.logger.warn("[PlayerLookup] Profile fetch error for '#{in_game_name}': #{e.message}")
    nil
  end

  private

  def check_chess_com(username)
    chess_com_client.player_exists?(username.downcase.strip)
  end

  def check_supercell(player_tag)
    tag = player_tag.strip.upcase
    tag = "##{tag}" unless tag.start_with?("#")
    supercell_client.player_exists?(tag)
  end

  def chess_com_client
    ApiClients::ChessCom.new(@provider.base_url)
  end

  def supercell_client
    ApiClients::Supercell.new(@provider.base_url, @provider.api_key)
  end
end
