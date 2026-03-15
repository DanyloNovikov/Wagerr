# frozen_string_literal: true

require "rails_helper"


RSpec.describe GameApi::ChessComVerifier do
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

  let(:p1) { "magnus" }
  let(:p2) { "hikaru" }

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

  describe "#verify" do
    context "when player1 (white) wins" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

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
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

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
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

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
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "agreed", black: "Hikaru", black_result: "agreed") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    context "when the game is a draw (insufficient material)" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "insufficient", black: "Hikaru", black_result: "insufficient") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    context "when no game exists between the two players" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ unrelated_game ]).verify }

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
      subject(:result) { build_chess_com_verifier(match, current_month_games: []).verify }

      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when a matching game ended before the match started" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ old_game ]).verify }

      let(:old_game) do
        chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned",
          end_time: 3.hours.ago.to_i)
      end


      it "ignores the stale game and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when there are multiple games between the same players after match start" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ older_game, newer_game ]).verify }

      let(:older_game) do
        chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned",
          end_time: 30.minutes.ago.to_i, url: "https://chess.com/game/older")
      end
      let(:newer_game) do
        chess_game(white: "Hikaru", white_result: "win", black: "Magnus", black_result: "timeout",
          end_time: 10.minutes.ago.to_i, url: "https://chess.com/game/newer")
      end


      it "uses the most recent game (sorted by -end_time)" do
        expect(result[:winner_name]).to eq("Hikaru")
      end
    end

    context "when the match started before the beginning of this month" do
      subject(:result) do
        build_chess_com_verifier(match,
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

    context "when player1 plays as black and wins" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Hikaru", white_result: "resigned", black: "Magnus", black_result: "win") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns Magnus as winner even when playing black" do
        expect(result[:winner_name]).to eq("Magnus")
      end
    end

    context "when API returns usernames in mixed case" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let!(:creator_mp) do
        create(:match_player, match: match, user: creator_user, role: "creator", in_game_name: "MAGNUS")
      end
      let(:game_data) { chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "checkmated") }


      it "matches case-insensitively" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end
    end

    context "when neither player's result is recognized" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "unknown_code", black: "Hikaru", black_result: "another_code") }


      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "includes both result codes in the error message" do
        expect(result[:details][:message]).to include("unknown_code").and include("another_code")
      end
    end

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

    context "when white wins by resignation" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "win", black: "Hikaru", black_result: "resigned") }

      it "returns winner_found with correct winner" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
        expect(result[:winner_name]).to eq("Magnus")
      end
    end

    context "when the game is a draw by repetition" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "repetition", black: "Hikaru", black_result: "repetition") }

      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    context "when the game is a draw by 50move rule" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "50move", black: "Hikaru", black_result: "50move") }

      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end
    end

    context "when black wins by abandonment" do
      subject(:result) { build_chess_com_verifier(match, current_month_games: [ game_data ]).verify }

      let(:game_data) { chess_game(white: "Magnus", white_result: "abandoned", black: "Hikaru", black_result: "win") }

      it "returns Hikaru as the winner" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
        expect(result[:winner_name]).to eq("Hikaru")
      end
    end
  end
end
