# frozen_string_literal: true

require "rails_helper"

# ---------------------------------------------------------------------------
# Faraday stubbing strategy
#
# ApiClients::Supercell builds its connection lazily.
# We use instance_double(ApiClients::Supercell) to control fetch_battlelog
# return values and raised errors without touching HTTP.
#
# Key implementation detail:
#   winner_name / loser_name in results are the player's "name" fields from
#   the battle data, NOT player tags. Tags are used only for matching.
#
# SupercellTag.normalize("#ABC123") => "#ABC123"
# SupercellTag.normalize("abc123")  => "#ABC123"
# ---------------------------------------------------------------------------

RSpec.describe GameApi::SupercellVerifier do
  # ---------------------------------------------------------------------------
  # Shared helpers
  # ---------------------------------------------------------------------------

  def build_verifier(match, battles:)
    verifier = described_class.new(match)
    client = instance_double(ApiClients::Supercell)
    allow(client).to receive(:fetch_battlelog).and_return(battles)
    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    verifier
  end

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

  # ---------------------------------------------------------------------------
  # Battle time helpers — Supercell format: "20240115T143022.000Z"
  # ---------------------------------------------------------------------------
  def supercell_time(time = Time.current)
    time.utc.strftime("%Y%m%dT%H%M%S.000Z")
  end

  # ---------------------------------------------------------------------------
  # Clash Royale battle fixture helpers
  # The "name" fields are what get returned as winner_name / loser_name.
  # ---------------------------------------------------------------------------
  def cr_battle(tag1:, tag2:, crowns1: 3, crowns2: 1,
    battle_time: :default,
    name1: "PlayerOne", name2: "PlayerTwo")
    bt = battle_time == :default ? supercell_time(30.minutes.ago) : battle_time
    hash = {
      "team" => [ { "tag" => tag1, "name" => name1, "crowns" => crowns1 } ],
      "opponent" => [ { "tag" => tag2, "name" => name2, "crowns" => crowns2 } ]
    }
    hash["battleTime"] = bt unless bt.nil?
    hash
  end

  # CR battle where battleTime key is explicitly nil (not absent)
  def cr_battle_with_nil_time(tag1:, tag2:, crowns1: 3, crowns2: 1, name1: "PlayerOne", name2: "PlayerTwo")
    {
      "battleTime" => nil,
      "team" => [ { "tag" => tag1, "name" => name1, "crowns" => crowns1 } ],
      "opponent" => [ { "tag" => tag2, "name" => name2, "crowns" => crowns2 } ]
    }
  end

  # ---------------------------------------------------------------------------
  # Brawl Stars battle fixture helpers
  # ---------------------------------------------------------------------------
  def bs_battle(tag1:, tag2:, result: "victory",
    battle_time: :default,
    name1: "BSPlayer1", name2: "BSPlayer2")
    bt = battle_time == :default ? supercell_time(30.minutes.ago) : battle_time
    {
      "battleTime" => bt,
      "battle" => {
        "result" => result,
        "teams" => [
          [ { "tag" => tag1, "name" => name1 } ],
          [ { "tag" => tag2, "name" => name2 } ]
        ]
      }
    }
  end

  # ---------------------------------------------------------------------------
  # Factories / shared setup
  # ---------------------------------------------------------------------------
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

  # Clash Royale match
  let(:cr_match) { create(:match, game: cr_game, status: "matched", started_at: match_started_at) }
  let!(:cr_creator_mp) do
    create(:match_player, match: cr_match, user: creator_user, role: "creator", in_game_name: "#ABC123")
  end
  let!(:cr_challenger_mp) do
    create(:match_player, match: cr_match, user: challenger_user, role: "challenger", in_game_name: "#XYZ789")
  end

  # Brawl Stars match
  let(:bs_match) { create(:match, game: bs_game, status: "matched", started_at: match_started_at) }
  let!(:bs_creator_mp) do
    create(:match_player, match: bs_match, user: creator_user, role: "creator", in_game_name: "#ABC123")
  end
  let!(:bs_challenger_mp) do
    create(:match_player, match: bs_match, user: challenger_user, role: "challenger", in_game_name: "#XYZ789")
  end

  let(:tag1) { "#ABC123" }
  let(:tag2) { "#XYZ789" }

  # ===========================================================================
  # Clash Royale code path
  # ===========================================================================
  describe "#verify (Clash Royale)" do
    # -------------------------------------------------------------------------
    # Happy path: player1 wins (more crowns)
    # -------------------------------------------------------------------------
    context "when player1 has more crowns" do
      subject(:result) { build_verifier(cr_match, battles: [ battle ]).verify }

      let(:battle) { cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1, name1: "PlayerOne", name2: "PlayerTwo") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      # winner_name is the player's display name, not tag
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

    # -------------------------------------------------------------------------
    # Happy path: player2 wins
    # -------------------------------------------------------------------------
    context "when player2 has more crowns" do
      subject(:result) { build_verifier(cr_match, battles: [ battle ]).verify }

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

    # -------------------------------------------------------------------------
    # Draw: equal crowns
    # -------------------------------------------------------------------------
    context "when both players have equal crowns" do
      subject(:result) { build_verifier(cr_match, battles: [ battle ]).verify }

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

    # -------------------------------------------------------------------------
    # Battle not found
    # -------------------------------------------------------------------------
    context "when no battle exists between the two players" do
      subject(:result) { build_verifier(cr_match, battles: [ unrelated_battle ]).verify }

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
      subject(:result) { build_verifier(cr_match, battles: []).verify }

      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Time filtering: battles before match start are ignored
    # -------------------------------------------------------------------------
    context "when a matching battle happened before the match started" do
      subject(:result) { build_verifier(cr_match, battles: [ old_battle ]).verify }

      let(:old_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 0,
          battle_time: supercell_time(3.hours.ago))
      end


      it "ignores the old battle and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Multiple battles: find uses first match in list order (API sends newest first)
    # -------------------------------------------------------------------------
    context "when there are multiple battles between the same players after match start" do
      # API returns newest first; find picks first match in list
      subject(:result) { build_verifier(cr_match, battles: [ newest_battle, older_battle ]).verify }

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

    # -------------------------------------------------------------------------
    # Reversed side: player2 on team, player1 on opponent
    # -------------------------------------------------------------------------
    context "when player2 is on the team side and player1 is on the opponent side" do
      # team=tag2 with 2 crowns, opponent=tag1 with 3 crowns → tag1 wins
      subject(:result) { build_verifier(cr_match, battles: [ battle ]).verify }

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
        # determine_clash_royale_result:
        #   team_player = team.find(tag1) || team.find(tag2) → finds tag2 (crowns=2)
        #   opp_player  = opp.find(tag1) || opp.find(tag2)  → finds tag1 (crowns=3)
        #   opp_crowns(3) > team_crowns(2) → opp wins → winner_tag = tag1
        #   find_player_name_by_tag looks up name for tag1 → "PlayerOne"
        expect(result[:winner_name]).to eq("PlayerOne")
      end

      it "returns player2 as loser" do
        expect(result[:loser_name]).to eq("PlayerTwo")
      end
    end

    # -------------------------------------------------------------------------
    # Tag normalization: in_game_name stored without # prefix
    # -------------------------------------------------------------------------
    context "when in_game_name is stored without the # prefix" do
      subject(:result) { build_verifier(cr_match, battles: [ battle ]).verify }

      let!(:cr_creator_mp) do
        create(:match_player, match: cr_match, user: creator_user, role: "creator", in_game_name: "ABC123")
      end
      let(:battle) { cr_battle(tag1: "#ABC123", tag2: "#XYZ789", crowns1: 3, crowns2: 1) }


      it "normalizes the tag and finds the battle" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # No provider api_key → STATUS_ERROR without API call
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # ApiError from Supercell (wrapped in VerificationError)
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # Faraday network error
    # -------------------------------------------------------------------------
    context "when a Faraday::ConnectionFailed is raised" do
      subject(:result) { build_faraday_erroring_verifier(cr_match).verify }

      it "returns status error" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_ERROR)
      end

      it "returns an empty raw_response" do
        expect(result[:raw_response]).to eq("")
      end
    end

    # -------------------------------------------------------------------------
    # Invalid battle time string
    # -------------------------------------------------------------------------
    context "when the battle has an unparseable battleTime string" do
      subject(:result) { build_verifier(cr_match, battles: [ bad_time_battle ]).verify }

      let(:bad_time_battle) do
        cr_battle(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1, battle_time: "not-a-time")
      end


      it "skips the battle with the bad time and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    context "when the battle has a nil battleTime" do
      subject(:result) { build_verifier(cr_match, battles: [ nil_time_battle ]).verify }

      let(:nil_time_battle) { cr_battle_with_nil_time(tag1: tag1, tag2: tag2, crowns1: 3, crowns2: 1) }


      it "skips the battle with nil time and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end
  end

  # ===========================================================================
  # Brawl Stars code path
  # ===========================================================================
  describe "#verify (Brawl Stars)" do
    # -------------------------------------------------------------------------
    # Happy path: player1 wins
    # -------------------------------------------------------------------------
    context "when player1 wins (result: 'victory')" do
      subject(:result) { build_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) { bs_battle(tag1: tag1, tag2: tag2, result: "victory", name1: "BSPlayer1", name2: "BSPlayer2") }


      it "returns status winner_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_WINNER_FOUND)
      end

      # winner_name is the player's display name from the battle data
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

    # -------------------------------------------------------------------------
    # Happy path: player2 wins (player1's log says 'defeat')
    # -------------------------------------------------------------------------
    context "when player1's battlelog shows 'defeat' (player2 won)" do
      subject(:result) { build_verifier(bs_match, battles: [ battle ]).verify }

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

    # -------------------------------------------------------------------------
    # Draw
    # -------------------------------------------------------------------------
    context "when the Brawl Stars battle result is 'draw'" do
      subject(:result) { build_verifier(bs_match, battles: [ battle ]).verify }

      let(:battle) { bs_battle(tag1: tag1, tag2: tag2, result: "draw") }


      it "returns status draw" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_DRAW)
      end

      it "does not set winner_name" do
        expect(result).not_to have_key(:winner_name)
      end
    end

    # -------------------------------------------------------------------------
    # Battle not found
    # -------------------------------------------------------------------------
    context "when no matching Brawl Stars battle exists" do
      subject(:result) { build_verifier(bs_match, battles: [ unrelated_battle ]).verify }

      let(:unrelated_battle) { bs_battle(tag1: "#AAAA11", tag2: "#BBBB22") }


      it "returns status not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Time filtering
    # -------------------------------------------------------------------------
    context "when the Brawl Stars battle occurred before match start" do
      subject(:result) { build_verifier(bs_match, battles: [ old_battle ]).verify }

      let(:old_battle) do
        bs_battle(tag1: tag1, tag2: tag2, result: "victory",
          battle_time: supercell_time(3.hours.ago))
      end


      it "ignores the old battle and returns not_found" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # Battle does not contain both players
    # -------------------------------------------------------------------------
    context "when the battle does not contain both player tags" do
      subject(:result) { build_verifier(bs_match, battles: [ battle ]).verify }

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


      # brawl_stars_match? requires all_tags.include?(tag1) AND include?(tag2)
      it "returns not_found since tag1 is absent from the battle" do
        expect(result[:status]).to eq(GameApi::BaseVerifier::STATUS_NOT_FOUND)
      end
    end

    # -------------------------------------------------------------------------
    # API error
    # -------------------------------------------------------------------------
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
end
