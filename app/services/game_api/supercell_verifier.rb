# frozen_string_literal: true

class GameApi::SupercellVerifier < GameApi::BaseVerifier
  def verify
    tag1 = normalize_tag(@player1.in_game_name)
    tag2 = normalize_tag(@player2.in_game_name)
    game_slug = @match.game.slug

    provider = @match.game.provider
    return { status: STATUS_ERROR, details: { message: "No provider configured for #{game_slug}" }, raw_response: "", source: "supercell_api" } unless provider&.api_key.present?

    battles = fetch_battlelog(provider.base_url, provider.api_key, tag1)
    battle = find_matching_battle(battles, tag1, tag2, game_slug)

    return { status: STATUS_NOT_FOUND, details: { message: "No battle found between #{tag1} and #{tag2} after match started" }, raw_response: battles.to_json, source: "supercell_api" } unless battle

    determine_result(battle, tag1, tag2, game_slug)
  rescue Faraday::Error => e
    { status: STATUS_ERROR, details: { message: e.message }, raw_response: "", source: "supercell_api" }
  end

  private

  def normalize_tag(tag)
    tag = tag.strip.upcase
    tag = "##{tag}" unless tag.start_with?("#")
    tag
  end

  def fetch_battlelog(api_url, api_key, player_tag)
    client = ApiClients::Supercell.new(api_url, api_key)
    client.fetch_battlelog(player_tag)
  rescue ApiClients::Supercell::ApiError => e
    raise VerificationError, e.message
  end

  def find_matching_battle(battles, tag1, tag2, game_slug)
    cutoff = match_started_at

    battles.find do |battle|
      battle_time = parse_battle_time(battle["battleTime"])
      next false if battle_time && battle_time < cutoff

      if game_slug == "clash-royale"
        clash_royale_match?(battle, tag1, tag2)
      else
        brawl_stars_match?(battle, tag1, tag2)
      end
    end
  end

  def clash_royale_match?(battle, tag1, tag2)
    team_tags = (battle["team"] || []).map { |p| p["tag"]&.upcase }
    opp_tags = (battle["opponent"] || []).map { |p| p["tag"]&.upcase }

    (team_tags.include?(tag1) && opp_tags.include?(tag2)) ||
      (team_tags.include?(tag2) && opp_tags.include?(tag1))
  end

  def brawl_stars_match?(battle, tag1, tag2)
    teams = battle.dig("battle", "teams") || []
    all_tags = teams.flatten.map { |p| p["tag"]&.upcase }
    all_tags.include?(tag1) && all_tags.include?(tag2)
  end

  def determine_result(battle, tag1, tag2, game_slug)
    if game_slug == "clash-royale"
      determine_clash_royale_result(battle, tag1, tag2)
    else
      determine_brawl_stars_result(battle, tag1, tag2)
    end
  end

  def determine_clash_royale_result(battle, tag1, tag2)
    team = battle["team"] || []
    opponent = battle["opponent"] || []

    team_player = team.find { |p| p["tag"]&.upcase == tag1 } || team.find { |p| p["tag"]&.upcase == tag2 }
    opp_player = opponent.find { |p| p["tag"]&.upcase == tag1 } || opponent.find { |p| p["tag"]&.upcase == tag2 }

    return { status: STATUS_ERROR, details: { message: "Could not find both players in battle" }, raw_response: battle.to_json, source: "supercell_api" } unless team_player && opp_player

    team_crowns = team.first&.dig("crowns") || 0
    opp_crowns = opponent.first&.dig("crowns") || 0

    if team_crowns == opp_crowns
      return { status: STATUS_DRAW, details: { team_crowns: team_crowns, opp_crowns: opp_crowns }, raw_response: battle.to_json, source: "supercell_api" }
    end

    # The "team" is from the perspective of the player whose battlelog we fetched (tag1)
    team_tag = team.first&.dig("tag")&.upcase
    winner_tag = team_crowns > opp_crowns ? team_tag : opponent.first&.dig("tag")&.upcase
    loser_tag = winner_tag == team_tag ? opponent.first&.dig("tag")&.upcase : team_tag

    winner_name = find_player_name_by_tag(battle, winner_tag)
    loser_name = find_player_name_by_tag(battle, loser_tag)

    {
      status: STATUS_WINNER_FOUND,
      winner_name: winner_name,
      loser_name: loser_name,
      details: { team_crowns: team_crowns, opp_crowns: opp_crowns, battle_time: battle["battleTime"] },
      raw_response: battle.to_json,
      source: "supercell_api"
    }
  end

  def determine_brawl_stars_result(battle, tag1, tag2)
    result = battle.dig("battle", "result")
    teams = battle.dig("battle", "teams") || []

    if result == "draw"
      return { status: STATUS_DRAW, details: { result: result }, raw_response: battle.to_json, source: "supercell_api" }
    end

    # Find which team tag1 is on
    tag1_team_idx = teams.index { |team| team.any? { |p| p["tag"]&.upcase == tag1 } }
    return { status: STATUS_ERROR, details: { message: "Could not find player in teams" }, raw_response: battle.to_json, source: "supercell_api" } unless tag1_team_idx

    # result is from the perspective of the player whose log we fetched
    tag1_won = (result == "victory")
    winner_tag = tag1_won ? tag1 : tag2
    loser_tag = tag1_won ? tag2 : tag1

    winner_name = find_player_name_by_tag_bs(teams, winner_tag)
    loser_name = find_player_name_by_tag_bs(teams, loser_tag)

    {
      status: STATUS_WINNER_FOUND,
      winner_name: winner_name,
      loser_name: loser_name,
      details: { result: result, battle_time: battle["battleTime"] },
      raw_response: battle.to_json,
      source: "supercell_api"
    }
  end

  def find_player_name_by_tag(battle, tag)
    all = (battle["team"] || []) + (battle["opponent"] || [])
    all.find { |p| p["tag"]&.upcase == tag }&.dig("name")
  end

  def find_player_name_by_tag_bs(teams, tag)
    teams.flatten.find { |p| p["tag"]&.upcase == tag }&.dig("name")
  end

  def parse_battle_time(time_str)
    return nil unless time_str

    # Supercell format: "20240115T143022.000Z"
    Time.parse(time_str)
  rescue ArgumentError
    nil
  end
end
