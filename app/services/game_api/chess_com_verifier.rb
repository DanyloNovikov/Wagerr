# frozen_string_literal: true

class GameApi::ChessComVerifier < GameApi::BaseVerifier
  # Chess.com result values that mean the player WON
  WIN_RESULTS = %w[win].freeze
  # Results that mean a draw (no winner)
  DRAW_RESULTS = %w[stalemate insufficient 50move repetition agreed timevsinsufficient].freeze
  # Results that mean the player LOST
  LOSS_RESULTS = %w[checkmated timeout resigned abandoned].freeze

  def verify
    username1 = ChessComUsername.normalize(@player1.in_game_name)
    username2 = ChessComUsername.normalize(@player2.in_game_name)

    games = fetch_recent_games(username1)
    game = find_matching_game(games, username1, username2)

    return { status: STATUS_NOT_FOUND, details: { message: "No game found between #{username1} and #{username2} after match started" }, raw_response: games.to_json, source: "chess_com_api" } unless game

    determine_result(game, username1, username2)
  rescue Faraday::Error => e
    { status: STATUS_ERROR, details: { message: e.message }, raw_response: "", source: "chess_com_api" }
  end

  private

  def fetch_recent_games(username)
    provider = @match.game.provider
    client = ApiClients::ChessCom.new(provider.base_url)

    # Try current month first, then previous month
    now = Time.current
    games = client.fetch_games(username, now.year, now.month)

    # If match started last month, also check previous month
    if match_started_at < now.beginning_of_month
      prev = now - 1.month
      games += client.fetch_games(username, prev.year, prev.month)
    end

    games
  end

  def find_matching_game(games, username1, username2)
    cutoff = match_started_at.to_i

    games
      .select { |g| g["end_time"].to_i > cutoff }
      .sort_by { |g| -g["end_time"].to_i }
      .find do |g|
        white = g.dig("white", "username")&.downcase
        black = g.dig("black", "username")&.downcase
        (white == username1 && black == username2) || (white == username2 && black == username1)
      end
  end

  def determine_result(game, username1, username2)
    white = game.dig("white", "username")&.downcase
    white_result = game.dig("white", "result")
    black_result = game.dig("black", "result")

    # Check for draw
    if DRAW_RESULTS.include?(white_result) || DRAW_RESULTS.include?(black_result)
      return {
        status: STATUS_DRAW,
        details: { white: game["white"]["username"], black: game["black"]["username"],
                   white_result: white_result, black_result: black_result,
                   end_time: game["end_time"], time_class: game["time_class"] },
        raw_response: game.to_json,
        source: "chess_com_api"
      }
    end

    # Determine winner
    winner_username = if WIN_RESULTS.include?(white_result)
                        game["white"]["username"]
    elsif WIN_RESULTS.include?(black_result)
                        game["black"]["username"]
    end

    unless winner_username
      return { status: STATUS_ERROR, details: { message: "Could not determine winner from results: #{white_result}/#{black_result}" }, raw_response: game.to_json, source: "chess_com_api" }
    end

    loser_username = if winner_username.downcase == game.dig("white", "username")&.downcase
                       game["black"]["username"]
    else
                       game["white"]["username"]
    end

    {
      status: STATUS_WINNER_FOUND,
      winner_name: winner_username,
      loser_name: loser_username,
      details: { white: game["white"]["username"], black: game["black"]["username"],
                 white_result: white_result, black_result: black_result,
                 end_time: game["end_time"], time_class: game["time_class"],
                 url: game["url"] },
      raw_response: game.to_json,
      source: "chess_com_api"
    }
  end
end
