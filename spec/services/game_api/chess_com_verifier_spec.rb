# frozen_string_literal: true

require "rails_helper"

# ---------------------------------------------------------------------------
# Faraday stubbing strategy
#
# ApiClients::ChessCom builds its connection lazily via `@connection ||= ...`.
# We build a stubbed Faraday connection and allow `connection` on the client
# instance to return it, without touching internal code of the verifier itself.
#
# The ChessCom client base_url is "https://api.chess.com".
# Paths called:
#   fetch_games(username, year, month) → GET /pub/player/:username/games/:year/:MM
# ---------------------------------------------------------------------------

RSpec.describe GameApi::ChessComVerifier do
  # ---------------------------------------------------------------------------
  # Shared test helpers
  # ---------------------------------------------------------------------------

  # Build a stubbed Faraday connection and inject it into a new
  # ApiClients::ChessCom instance. The verifier under test will create its
  # own client instance; we intercept that creation with allow().to receive().
  def stub_chess_com_games(games_current_month:, games_prev_month: [], base_url: "https://api.chess.com")
    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      # current-month path — the verifier always fetches this
      stub.get(%r{/pub/player/.+/games/\d{4}/\d{2}}) do
        [ 200, { "Content-Type" => "application/json" }, { "games" => games_current_month }.to_json ]
      end
    end

    conn = Faraday.new(url: base_url) do |f|
      f.response :json
      f.adapter :test, stubs
    end

    # Return an injector so callers can customize per-test
    conn
  end

  # Build a ChessCom client double whose `fetch_games` returns controlled data.
  # Returns the verifier with the client already injected.
  def build_verifier(match, current_month_games:, prev_month_games: nil)
    verifier = described_class.new(match)

    client = instance_double(ApiClients::ChessCom)
    allow(client).to receive(:fetch_games).and_return(current_month_games)

    if prev_month_games
      # When match started last month the verifier calls fetch_games twice.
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

  # ---------------------------------------------------------------------------
  # Factories / shared setup
  # ---------------------------------------------------------------------------
  let(:provider) { create(:provider, :chess_com) }
  let(:game) { create(:game, provider: provider) }
  let!(:token) { create(:token) }
  let(:match_started_at) { 1.hour.ago }
  let(:match) { create(:match, game: game, status: "matched", started_at: match_started_at) }
  let(:creator_user) { create(:user) }
  let(:challenger_user) { create(:user) }
  let!(:creator_mp) do
    create(:match_player, match: match, user: creator_user, role: "creator", in_game_name: "Magnus")
  end
  let!(:challenger_mp) do
    create(:match_player, match: match, user: challenger_user, role: "challenger", in_game_name: "Hikaru")
  end

  # Normalised names (downcase)
  let(:p1) { "magnus" }
  let(:p2) { "hikaru" }

  # ---------------------------------------------------------------------------
  # Game fixtures — helpers to build Chess.com API game hashes
  # ---------------------------------------------------------------------------
  def chess_game(white:, white_result:, black:, black_result:, end_time: Time.current.to_i, time_class: "blitz", url: "https://chess.com/game/1")
    {
      "white" => { "username" => white, "result" => white_result },
      "black" => { "username" => black, "result" => black_result },
      "end_time" => end_time,
      "time_class" => time_class,
      "url" => url
    }
  end

  # ---------------------------------------------------------------------------
  # Result constants
  # ---------------------------------------------------------------------------
  describe "WIN_RESULTS / DRAW_RESULTS / LOSS_RESULTS" do
    it "marks 'win' as a win" do
      expect(described_class::WIN_RESULTS).to include("win")
    end

    it "marks checkmated/timeout/resigned/abandoned as losses" do
      expect(described_class::LOSS_RESULTS).to include("checkmated", "timeout", "resigned", "abandoned")
    end

    it "marks stalemate/insufficient/50move/repetition/agreed/timevsinsufficient as draws" do
      expect(described_class::DRAW_RESULTS).to include("stalemate", "insufficient", "50move",
        "repetition", "agreed", "timevsinsufficient")
    end
  end

  # ---------------------------------------------------------------------------
  # #verify — happy path: player1 wins
  # ---------------------------------------------------------------------------
  describe "#verify" do
    context "when player1 (white) wins" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "checkmated") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns the correct winner_name" do
        expect(result[:winner_name]).to eq("Magnus")
      end

      it "returns the correct loser_name" do
        expect(result[:loser_name]).to eq("Hikaru")
      end

      it "sets source to chess_com_api" do
        expect(result[:source]).to eq("chess_com_api")
      end

      it "includes game details" do
        expect(result[:details]).to include(white: "Magnus", black: "Hikaru",
          white_result: "win", black_result: "checkmated")
      end

      it "includes raw_response as a JSON string" do
        expect { JSON.parse(result[:raw_response]) }.not_to raise_error
      end
    end

    context "when player2 (black) wins" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "timeout", black: "Hikaru", black_result: "win") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns player2 as winner" do
        expect(result[:winner_name]).to eq("Hikaru")
      end

      it "returns player1 as loser" do
        expect(result[:loser_name]).to eq("Magnus")
      end
    end

    context "when the game is a draw (stalemate)" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "stalemate", black: "Hikaru", black_result: "stalemate") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end

      it "does not set winner_name" do
        expect(result).not_to have_key(:winner_name)
      end

      it "sets source to chess_com_api" do
        expect(result[:source]).to eq("chess_com_api")
      end
    end

    context "when the game is a draw (agreed)" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "agreed", black: "Hikaru", black_result: "agreed") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    context "when the game is a draw (insufficient material)" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "insufficient", black: "Hikaru", black_result: "insufficient") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    # -------------------------------------------------------------------------
    # Game not found
    # -------------------------------------------------------------------------
    context "when no game exists between the two players" do
      subject(:result) { build_verifier(match, current_month_games: [ unrelated_game ]).verify }

      let(:unrelated_game) { chess_game(white: "stranger1", white_result: "win", black: "stranger2", black_result: "checkmated") }


      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end

      it "includes both usernames in the details message" do
        expect(result[:details][:message]).to include(p1).and include(p2)
      end

      it "sets source to chess_com_api" do
        expect(result[:source]).to eq("chess_com_api")
      end
    end

    context "when the game list is empty" do
      subject(:result) { build_verifier(match, current_month_games: []).verify }

      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Time filtering: games before match start are ignored
    # -------------------------------------------------------------------------
    context "when a matching game ended before the match started" do
      subject(:result) { build_verifier(match, current_month_games: [ old_game ]).verify }

      let(:old_game) do
        chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned",
          end_time: 3.hours.ago.to_i)
      end


      it "ignores the stale game and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when there are multiple games between the same players after match start" do
      subject(:result) { build_verifier(match, current_month_games: [ older_game, newer_game ]).verify }

      let(:older_game) do
        chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned",
          end_time: 30.minutes.ago.to_i, url: "https://chess.com/game/older")
      end
      let(:newer_game) do
        chess_game(white: "Hikaru", white_result: "win", black: "Magnus", black_result: "timeout",
          end_time: 10.minutes.ago.to_i, url: "https://chess.com/game/newer")
      end


      it "uses the most recent game (sorted by -end_time)" do
        # newest game has Hikaru winning
        expect(result[:winner_name]).to eq("Hikaru")
      end
    end

    # -------------------------------------------------------------------------
    # Cross-month: match started last month
    # -------------------------------------------------------------------------
    context "when the match started before the beginning of this month" do
      subject(:result) do
        build_verifier(match,
          current_month_games: [],
          prev_month_games: [ prev_month_game ]).verify
      end

      let(:match_started_at) { (Time.current.beginning_of_month - 1.day) }
      let(:prev_month_game) do
        chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned",
          end_time: (match_started_at + 1.hour).to_i)
      end


      it "also searches the previous month and finds the game" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns the correct winner from the previous month's game" do
        expect(result[:winner_name]).to eq("Magnus")
      end
    end

    # -------------------------------------------------------------------------
    # Player order: player1 can be either white or black
    # -------------------------------------------------------------------------
    context "when player1 plays as black and wins" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Hikaru", white_result: "resigned", black: "Magnus", black_result: "win") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns Magnus as winner even when playing black" do
        expect(result[:winner_name]).to eq("Magnus")
      end
    end

    # -------------------------------------------------------------------------
    # Case insensitivity
    # -------------------------------------------------------------------------
    context "when API returns usernames in mixed case" do
      # API returns uppercase, in_game_name stored as mixed
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let!(:creator_mp) do
        create(:match_player, match: match, user: creator_user, role: "creator", in_game_name: "MAGNUS")
      end
      let(:game_data) { chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "checkmated") }


      it "matches case-insensitively" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Unknown result codes → STATUS_ERROR
    # -------------------------------------------------------------------------
    context "when neither player's result is recognized" do
      subject(:result) { build_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "unknown_code", black: "Hikaru", black_result: "another_code") }


      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "includes both result codes in the error message" do
        expect(result[:details][:message]).to include("unknown_code").and include("another_code")
      end
    end

    # -------------------------------------------------------------------------
    # Faraday errors
    # -------------------------------------------------------------------------
    context "when the Chess.com API raises a Faraday::ConnectionFailed" do
      subject(:result) do
        client = instance_double(ApiClients::ChessCom)
        allow(client).to receive(:fetch_games).and_raise(Faraday::ConnectionFailed.new("Connection refused"))
        allow(ApiClients::ChessCom).to receive(:new).and_return(client)
        described_class.new(match).verify
      end

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "includes the error message in details" do
        expect(result[:details][:message]).to be_present
      end

      it "sets source to chess_com_api" do
        expect(result[:source]).to eq("chess_com_api")
      end

      it "returns an empty raw_response" do
        expect(result[:raw_response]).to eq("")
      end
    end

    context "when the Chess.com API raises a Faraday::TimeoutError" do
      subject(:result) do
        client = instance_double(ApiClients::ChessCom)
        allow(client).to receive(:fetch_games).and_raise(Faraday::TimeoutError.new("timeout"))
        allow(ApiClients::ChessCom).to receive(:new).and_return(client)
        described_class.new(match).verify
      end

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end
    end
  end
end
