# frozen_string_literal: true

module ChessComHelper
  def chess_game(white:, white_result:, black:, black_result:, end_time: Time.current.to_i, time_class: "blitz", url: "https://chess.com/game/1")
    {
      "white" => { "username" => white, "result" => white_result },
      "black" => { "username" => black, "result" => black_result },
      "end_time" => end_time,
      "time_class" => time_class,
      "url" => url
    }
  end

  def build_chess_com_verifier(match, current_month_games:, prev_month_games: nil)
    verifier = GameApi::ChessComVerifier.new(match)

    client = instance_double(ApiClients::ChessCom)
    allow(client).to receive(:fetch_games).and_return(current_month_games)

    if prev_month_games
      allow(client).to receive(:fetch_games)
        .with(anything, Time.current.year, Time.current.month)
        .and_return(current_month_games)
      allow(client).to receive(:fetch_games)
        .with(anything, (Time.current - 1.month).year, (Time.current - 1.month).month)
        .and_return(prev_month_games)
    end

    allow(ApiClients::ChessCom).to receive(:new).and_return(client)
    verifier
  end

  def stub_chess_com_client(player_exists: true, profile: nil, raise_error: nil)
    client = instance_double(ApiClients::ChessCom)

    if raise_error
      allow(client).to receive(:player_exists?).and_raise(raise_error)
      allow(client).to receive(:fetch_profile).and_raise(raise_error)
    else
      allow(client).to receive(:player_exists?).and_return(player_exists)
      allow(client).to receive(:fetch_profile).and_return(profile)
    end

    allow(ApiClients::ChessCom).to receive(:new).and_return(client)
    client
  end
end

module SupercellHelper
  def stub_supercell_client(player_exists: true, profile: nil, raise_error: nil)
    client = instance_double(ApiClients::Supercell)

    if raise_error
      allow(client).to receive(:player_exists?).and_raise(raise_error)
      allow(client).to receive(:fetch_profile).and_raise(raise_error)
    else
      allow(client).to receive_messages(player_exists?: player_exists, fetch_profile: profile)
    end

    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    client
  end

  def build_supercell_verifier(match, battles:)
    verifier = GameApi::SupercellVerifier.new(match)
    client = instance_double(ApiClients::Supercell)
    allow(client).to receive(:fetch_battlelog).and_return(battles)
    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    verifier
  end

  def supercell_time(time = Time.current)
    time.utc.strftime("%Y%m%dT%H%M%S.000Z")
  end

  def cr_battle(tag1:, tag2:, crowns1: 3, crowns2: 1, battle_time: :default, name1: "PlayerOne", name2: "PlayerTwo")
    bt = battle_time == :default ? supercell_time(30.minutes.ago) : battle_time
    hash = {
      "team" => [{ "tag" => tag1, "name" => name1, "crowns" => crowns1 }],
      "opponent" => [{ "tag" => tag2, "name" => name2, "crowns" => crowns2 }]
    }
    hash["battleTime"] = bt unless bt.nil?
    hash
  end

  def bs_battle(tag1:, tag2:, result: "victory", battle_time: :default, name1: "BSPlayer1", name2: "BSPlayer2")
    bt = battle_time == :default ? supercell_time(30.minutes.ago) : battle_time
    {
      "battleTime" => bt,
      "battle" => {
        "result" => result,
        "teams" => [
          [{ "tag" => tag1, "name" => name1 }],
          [{ "tag" => tag2, "name" => name2 }]
        ]
      }
    }
  end
end

RSpec.configure do |config|
  config.include ChessComHelper
  config.include SupercellHelper
end
