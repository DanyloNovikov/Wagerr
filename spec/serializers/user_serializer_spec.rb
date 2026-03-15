# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserSerializer do
  subject(:serializer) { described_class.new(user) }

  let(:user) do
    create(:user, nickname: "ChessMaster", trust_score: 87.5, matches_won: 10,
           matches_lost: 3, matches_drawn: 1)
  end


  describe "#as_json" do
    subject(:result) { serializer.as_json }

    it "includes the expected keys" do
      expect(result.keys).to contain_exactly(:id, :starknet_address, :nickname,
                                              :display_name, :trust_score)
    end

    it "serializes the id" do
      expect(result[:id]).to eq(user.id)
    end

    it "serializes the starknet_address" do
      expect(result[:starknet_address]).to eq(user.starknet_address)
    end

    it "serializes the nickname" do
      expect(result[:nickname]).to eq("ChessMaster")
    end

    it "serializes the display_name" do
      expect(result[:display_name]).to eq(user.display_name)
    end

    it "serializes the trust_score" do
      expect(result[:trust_score]).to eq(87.5)
    end
  end

  describe "#full" do
    subject(:result) { serializer.full }

    it "includes all base keys plus extended keys" do
      expect(result).to include(:id, :starknet_address, :nickname, :display_name,
                                 :trust_score, :matches_won, :matches_lost,
                                 :matches_drawn, :game_defaults)
    end

    it "serializes matches_won" do
      expect(result[:matches_won]).to eq(10)
    end

    it "serializes matches_lost" do
      expect(result[:matches_lost]).to eq(3)
    end

    it "serializes matches_drawn" do
      expect(result[:matches_drawn]).to eq(1)
    end

    it "returns an empty hash for game_defaults when none exist" do
      expect(result[:game_defaults]).to eq({})
    end

    context "with game defaults" do
      let(:game) { create(:game) }

      before do
        user.user_game_settings.create!(game: game, default_in_game_name: "MyIGN")
      end

      it "includes the game slug mapped to the in-game name" do
        expect(result[:game_defaults][game.slug]).to eq("MyIGN")
      end

      it "includes multiple game defaults" do
        game2 = create(:game)
        user.user_game_settings.create!(game: game2, default_in_game_name: "OtherIGN")
        expect(result[:game_defaults].keys).to contain_exactly(game.slug, game2.slug)
      end
    end
  end

  describe ".many" do
    let(:user2) { create(:user, nickname: "Rival") }

    it "returns an array of serialized user hashes" do
      result = described_class.many([ user, user2 ])
      nicknames = result.map { |h| h[:nickname] }
      expect(nicknames).to contain_exactly("ChessMaster", "Rival")
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "user without nickname" do
    let(:no_nick) { create(:user, nickname: nil) }

    it "uses abbreviated address as display_name in as_json" do
      result = described_class.new(no_nick).as_json
      expect(result[:display_name]).to eq(no_nick.abbreviated_address)
    end

    it "serializes nickname as nil" do
      result = described_class.new(no_nick).as_json
      expect(result[:nickname]).to be_nil
    end
  end

  describe "as_json excludes extended fields" do
    subject(:result) { serializer.as_json }

    it "does not include matches_won" do
      expect(result).not_to have_key(:matches_won)
    end

    it "does not include game_defaults" do
      expect(result).not_to have_key(:game_defaults)
    end
  end
end
