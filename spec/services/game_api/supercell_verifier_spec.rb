# frozen_string_literal: true

require "rails_helper"


RSpec.describe GameApi::SupercellVerifier do
  def build_erroring_verifier(match, message: "Supercell API error: 503")
    verifier = described_class.new(match)
    client = instance_double(ApiClients::Supercell)
    allow(client).to receive(:fetch_battlelog).and_raise(ApiClients::Supercell::ApiError, message)
    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    verifier
  end

  def build_faraday_erroring_verifier(match, error_class: Faraday::ConnectionFailed)
    verifier = described_class.new(match)
    client = instance_double(ApiClients::Supercell)
    allow(client).to receive(:fetch_battlelog).and_raise(error_class.new("network error"))
    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    verifier
  end

  def cr_battle_with_nil_time(tag1:, tag2:, crowns1: 3, crowns2: 1, name1: "PlayerOne", name2: "PlayerTwo")
    {
      "battleTime" => nil,
      "team" => [{ "tag" => tag1, "name" => name1, "crowns" => crowns1 }],
      "opponent" => [{ "tag" => tag2, "name" => name2, "crowns" => crowns2 }]
    }
  end

  let(:supercell_provider) { create(:provider, :supercell) }

  let(:cr_game) do
    create(:game, slug: "clash-royale", name: "Clash Royale", api_type: "supercell", provider: supercell_provider)
  end

  let(:bs_game) do
    create(:game, slug: "brawl-stars", name: "Brawl Stars", api_type: "supercell", provider: supercell_provider)
  end

  let!(:token) { create(:token) }
  let(:match_started_at) { 1.hour.ago }

  let(:creator_user) { create(:user) }
  let(:challenger_user) { create(:user) }

  let(:cr_match) { create(:match, game: cr_game, status: "matched", started_at: match_started_at) }
  let!(:cr_creator_mp) do
    create(:match_player, match: cr_match, user: creator_user, role: "creator", in_game_name: "#ABC123")
  end
  let!(:cr_challenger_mp) do
    create(:match_player, match: cr_match, user: challenger_user, role: "challenger", in_game_name: "#XYZ789")
  end

  let(:bs_match) { create(:match, game: bs_game, status: "matched", started_at: match_started_at) }
  let!(:bs_creator_mp) do
    create(:match_player, match: bs_match, user: creator_user, role: "creator", in_game_name: "#ABC123")
  end
  let!(:bs_challenger_mp) do
    create(:match_player, match: bs_match, user: challenger_user, role: "challenger", in_game_name: "#XYZ789")
  end

  let(:tag1) { "#ABC123" }
  let(:tag2) { "#XYZ789" }

  describe "#verify (Clash Royale)" do
    context "when player1 has more crowns" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ battle ]).verify }

      let(:battle) { cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1, name1: "PlayerOne", name2: "PlayerTwo") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns player1's display name as winner_name" do
        expect(result[:winner_name]).to eq("PlayerOne")
      end

      it "returns player2's display name as loser_name" do
        expect(result[:loser_name]).to eq("PlayerTwo")
      end

      it "sets source to supercell_api" do
        expect(result[:source]).to eq("supercell_api")
      end

      it "includes crown counts in details" do
        expect(result[:details]).to include(team_crowns: 3, opp_crowns: 1)
      end

      it "includes a parseable raw_response" do
        expect { JSON.parse(result[:raw_response]) }.not_to raise_error
      end
    end

    context "when player2 has more crowns" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ battle ]).verify }

      let(:battle) { cr_battle(tag1: tag1, tag2: tag2, crowns1: 1, crowns2: 3, name1: "PlayerOne", name2: "PlayerTwo") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns player2's display name as winner_name" do
        expect(result[:winner_name]).to eq("PlayerTwo")
      end

      it "returns player1's display name as loser_name" do
        expect(result[:loser_name]).to eq("PlayerOne")
      end
    end

    context "when both players have equal crowns" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ battle ]).verify }

      let(:battle) { cr_battle(tag1: tag1, tag2: tag2, crowns1: 2, crowns2: 2) }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end

      it "does not include winner_name" do
        expect(result).not_to have_key(:winner_name)
      end

      it "includes crown counts in details" do
        expect(result[:details]).to include(team_crowns: 2, opp_crowns: 2)
      end
    end

    context "when no battle exists between the two players" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ unrelated_battle ]).verify }

      let(:unrelated_battle) { cr_battle(tag1: "#AAAA11", tag2: "#BBBB22") }


      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end

      it "mentions both player tags in the message" do
        expect(result[:details][:message]).to include(tag1).and include(tag2)
      end

      it "sets source to supercell_api" do
        expect(result[:source]).to eq("supercell_api")
      end
    end

    context "when the battle list is empty" do
      subject(:result) { build_supercell_verifier(cr_match, battles: []).verify }

      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when a matching battle happened before the match started" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ old_battle ]).verify }

      let(:old_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 0,
          battle_time: supercell_time(3.hours.ago))
      end


      it "ignores the old battle and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when there are multiple battles between the same players after match start" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ newest_battle, older_battle ]).verify }

      let(:newest_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 0, name1: "PlayerOne",
          battle_time: supercell_time(20.minutes.ago))
      end
      let(:older_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 0, crowns2: 3, name2: "PlayerTwo",
          battle_time: supercell_time(40.minutes.ago))
      end


      it "uses the first battle in the list (most recent per API ordering)" do
        expect(result[:winner_name]).to eq("PlayerOne")
      end
    end

    context "when player2 is on the team side and player1 is on the opponent side" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ battle ]).verify }

      let(:battle) do
        {
          "battleTime" => supercell_time(30.minutes.ago),
          "team" => [ { "tag" => tag2, "name" => "PlayerTwo", "crowns" => 2 } ],
          "opponent" => [ { "tag" => tag1, "name" => "PlayerOne", "crowns" => 3 } ]
        }
      end


      it "still finds the battle regardless of team/opponent side" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "resolves the winner by crown count (opponent side wins with more crowns)" do
        expect(result[:winner_name]).to eq("PlayerOne")
      end

      it "returns player2 as loser" do
        expect(result[:loser_name]).to eq("PlayerTwo")
      end
    end

    context "when in_game_name is stored without the # prefix" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ battle ]).verify }

      let!(:cr_creator_mp) do
        create(:match_player, match: cr_match, user: creator_user, role: "creator", in_game_name: "ABC123")
      end
      let(:battle) { cr_battle(tag1: "#ABC123", tag2: "#XYZ789", crowns1: 3, crowns2: 1) }


      it "normalizes the tag and finds the battle" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end
    end

    context "when the provider has no api_key" do
      subject(:result) { described_class.new(cr_match_no_key).verify }

      let(:provider_without_key) do
        create(:provider, provider_type: "supercell", base_url: "https://api.clashroyale.com/v1", api_key: nil)
      end
      let(:cr_game_no_key) do
        create(:game, slug: "clash-royale-nokey", name: "Clash Royale NoKey",
          api_type: "supercell", provider: provider_without_key)
      end
      let(:cr_match_no_key) do
        create(:match, game: cr_game_no_key, status: "matched", started_at: match_started_at)
      end
      let!(:cr_mp1_no_key) do
        create(:match_player, match: cr_match_no_key, user: creator_user, role: "creator", in_game_name: "#ABC123")
      end
      let!(:cr_mp2_no_key) do
        create(:match_player, match: cr_match_no_key, user: challenger_user, role: "challenger", in_game_name: "#XYZ789")
      end


      it "returns status error immediately" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "mentions the missing provider in the error message" do
        expect(result[:details][:message]).to include("No provider configured")
      end

      it "does not call the Supercell API" do
        expect(ApiClients::Supercell).not_to receive(:new)
        result
      end
    end

    context "when the Supercell API returns a non-success response" do
      subject(:result) { build_erroring_verifier(cr_match, message: "Supercell API error: 503 — Service Unavailable").verify }

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "includes the error message in details" do
        expect(result[:details][:message]).to include("503")
      end

      it "sets source to supercell_api" do
        expect(result[:source]).to eq("supercell_api")
      end
    end

    context "when a Faraday::ConnectionFailed is raised" do
      subject(:result) { build_faraday_erroring_verifier(cr_match).verify }

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "returns an empty raw_response" do
        expect(result[:raw_response]).to eq("")
      end
    end

    context "when the battle has an unparseable battleTime string" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ bad_time_battle ]).verify }

      let(:bad_time_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1, battle_time: "not-a-time")
      end


      it "skips the battle with the bad time and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when the battle has a nil battleTime" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [ nil_time_battle ]).verify }

      let(:nil_time_battle) { cr_battle_with_nil_time(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1) }


      it "skips the battle with nil time and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end
  end

  describe "#verify (Brawl Stars)" do
    context "when player1 wins (result: 'victory')" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) { bs_battle(tag1: tag1, tag2: tag2, result: "victory", name1: "BSPlayer1", name2: "BSPlayer2") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns player1's display name as winner_name" do
        expect(result[:winner_name]).to eq("BSPlayer1")
      end

      it "returns player2's display name as loser_name" do
        expect(result[:loser_name]).to eq("BSPlayer2")
      end

      it "sets source to supercell_api" do
        expect(result[:source]).to eq("supercell_api")
      end
    end

    context "when player1's battlelog shows 'defeat' (player2 won)" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) { bs_battle(tag1: tag1, tag2: tag2, result: "defeat", name1: "BSPlayer1", name2: "BSPlayer2") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      it "returns player2's display name as winner_name" do
        expect(result[:winner_name]).to eq("BSPlayer2")
      end

      it "returns player1's display name as loser_name" do
        expect(result[:loser_name]).to eq("BSPlayer1")
      end
    end

    context "when the Brawl Stars battle result is 'draw'" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) { bs_battle(tag1: tag1, tag2: tag2, result: "draw") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end

      it "does not set winner_name" do
        expect(result).not_to have_key(:winner_name)
      end
    end

    context "when no matching Brawl Stars battle exists" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ unrelated_battle ]).verify }

      let(:unrelated_battle) { bs_battle(tag1: "#AAAA11", tag2: "#BBBB22") }


      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when the Brawl Stars battle occurred before match start" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ old_battle ]).verify }

      let(:old_battle) do
        bs_battle(tag1: tag1, tag2: tag2, result: "victory",
          battle_time: supercell_time(3.hours.ago))
      end


      it "ignores the old battle and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when the battle does not contain both player tags" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) do
        {
          "battleTime" => supercell_time(30.minutes.ago),
          "battle" => {
            "result" => "victory",
            "teams" => [
              [ { "tag" => "#DIFFERENT1", "name" => "Someone" } ],
              [ { "tag" => tag2, "name" => "PlayerTwo" } ]
            ]
          }
        }
      end


      it "returns not_found since tag1 is absent from the battle" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when the Supercell API raises an ApiError for Brawl Stars" do
      subject(:result) { build_erroring_verifier(bs_match, message: "Rate limit exceeded").verify }

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "includes the error message" do
        expect(result[:details][:message]).to include("Rate limit exceeded")
      end
    end

    context "when a Faraday::TimeoutError is raised for Brawl Stars" do
      subject(:result) { build_faraday_erroring_verifier(bs_match, error_class: Faraday::TimeoutError).verify }

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end
    end
  end

  describe "edge cases" do
    context "when CR battle has nil crowns" do
      subject(:result) { build_supercell_verifier(cr_match, battles: [battle]).verify }

      let(:battle) do
        {
          "battleTime" => supercell_time(30.minutes.ago),
          "team" => [{ "tag" => tag1, "name" => "PlayerOne" }],
          "opponent" => [{ "tag" => tag2, "name" => "PlayerTwo", "crowns" => 2 }]
        }
      end

      it "treats missing crowns as 0 and opponent wins" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
        expect(result[:winner_name]).to eq("PlayerTwo")
      end
    end

    context "when BS battle has tag1 missing from all teams" do
      subject(:result) { build_supercell_verifier(bs_match, battles: [battle]).verify }

      let(:battle) do
        {
          "battleTime" => supercell_time(30.minutes.ago),
          "battle" => {
            "result" => "victory",
            "teams" => [
              [{ "tag" => "#DIFFERENT", "name" => "Other" }],
              [{ "tag" => tag2, "name" => "BSPlayer2" }]
            ]
          }
        }
      end

      it "returns not_found since tag1 is absent" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when ApiError is raised inside fetch_battlelog" do
      it "wraps it as VerificationError and returns status error" do
        verifier = described_class.new(cr_match)
        client = instance_double(ApiClients::Supercell)
        allow(client).to receive(:fetch_battlelog)
          .and_raise(ApiClients::Supercell::ApiError, "503 Service Unavailable")
        allow(ApiClients::Supercell).to receive(:new).and_return(client)

        result = verifier.verify
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
        expect(result[:details][:message]).to include("503")
      end
    end
  end
end
