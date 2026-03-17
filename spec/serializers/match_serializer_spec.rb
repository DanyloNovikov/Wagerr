# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchSerializer do
  let!(:token) { create(:token) }
  let(:game) { create(:game) }
  let(:creator_user) { create(:user, nickname: "Creator") }
  let(:challenger_user) { create(:user, nickname: "Challenger") }

  let(:the_match) do
    m = create(:match, game: game, token: token, wager_amount_wei: "1000000000000000000",
               status: "waiting")
    create(:match_player, match: m, user: creator_user, role: "creator",
           in_game_name: "CreatorIGN")
    m
  end

  describe "#as_json" do
    subject(:result) { described_class.new(the_match).as_json }

    it "includes all expected top-level keys" do
      expect(result.keys).to contain_exactly(
        :id, :slug, :status, :wager_display, :wager_amount_wei, :currency, :token,
        :commission_rate, :created_at, :game, :players, :private, :invite_code,
        :opponent_restrictions
      )
    end

    it "serializes the id" do
      expect(result[:id]).to eq(the_match.id)
    end

    it "serializes the status" do
      expect(result[:status]).to eq("waiting")
    end

    it "serializes the wager_amount_wei" do
      expect(result[:wager_amount_wei]).to eq("1000000000000000000")
    end

    it "serializes the currency as the token code" do
      expect(result[:currency]).to eq("STRK")
    end

    it "serializes the token as a nested hash" do
      expect(result[:token]).to include(:id, :code, :symbol, :decimals)
    end

    it "serializes the commission_rate" do
      expect(result[:commission_rate]).to eq(3.5)
    end

    it "serializes game with name and slug" do
      expect(result[:game]).to eq({ name: game.name, slug: game.slug })
    end

    it "serializes players as an array of match player hashes" do
      expect(result[:players]).to be_an(Array)
      expect(result[:players].first).to include(:role, :in_game_name, :user)
    end

    it "serializes private flag" do
      expect(result[:private]).to be false
    end

    context "invite_code visibility" do
      let(:private_match) do
        m = create(:match, :private, game: game, token: token)
        create(:match_player, match: m, user: creator_user, role: "creator",
               in_game_name: "PrivCreator")
        m
      end

      it "returns nil for invite_code when viewer is nil" do
        result = described_class.new(private_match).as_json
        expect(result[:invite_code]).to be_nil
      end

      it "returns nil for invite_code when viewer is not a participant" do
        outsider = create(:user)
        result = described_class.new(private_match, viewer: outsider).as_json
        expect(result[:invite_code]).to be_nil
      end

      it "returns the invite_code when viewer is the creator" do
        result = described_class.new(private_match, viewer: creator_user).as_json
        expect(result[:invite_code]).to eq(private_match.invite_code)
      end

      it "returns the invite_code when viewer is the challenger" do
        create(:match_player, match: private_match, user: challenger_user,
               role: "challenger", in_game_name: "PrivChallenger")
        result = described_class.new(private_match, viewer: challenger_user).as_json
        expect(result[:invite_code]).to eq(private_match.invite_code)
      end
    end

    describe "wager_display" do
      it "formats wager_amount_wei as a human-readable string with the token symbol" do
        expect(result[:wager_display]).to eq("1 STRK")
      end
    end

    it "serializes slug" do
      expect(result[:slug]).to eq(the_match.slug)
    end

    it "serializes created_at" do
      expect(result[:created_at]).to be_present
    end

    it "returns nil invite_code for a public match (no code generated)" do
      expect(result[:invite_code]).to be_nil
    end

    context "with both players" do
      before do
        create(:match_player, match: the_match, user: challenger_user,
               role: "challenger", in_game_name: "ChallengerIGN")
      end

      it "serializes both players" do
        result = described_class.new(the_match).as_json
        roles = result[:players].map { |p| p[:role] }
        expect(roles).to contain_exactly("creator", "challenger")
      end
    end
  end

  describe ".many" do
    let(:match2) { create(:match, game: game, token: token) }

    it "returns an array of serialized match hashes" do
      result = described_class.many([ the_match, match2 ])
      expect(result).to be_an(Array)
      expect(result.size).to eq(2)
      expect(result.first).to include(:id, :status, :game)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end
end
