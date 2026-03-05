# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserSerializer do
  let(:user) do
    create(:user, nickname: "ChessMaster", trust_score: 87.5, matches_won: 10,
           matches_lost: 3, matches_drawn: 1)
  end
  subject(:serializer) { described_class.new(user) }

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
                                 :matches_drawn, :avatar_url, :game_defaults)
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

    it "returns nil for avatar_url when no avatar is attached" do
      expect(result[:avatar_url]).to be_nil
    end

    it "returns an empty hash for game_defaults when none exist" do
      expect(result[:game_defaults]).to eq({})
    end
  end

  describe ".many" do
    let(:user2) { create(:user, nickname: "Rival") }

    it "returns an array of serialized user hashes" do
      result = described_class.many([user, user2])
      nicknames = result.map { |h| h[:nickname] }
      expect(nicknames).to contain_exactly("ChessMaster", "Rival")
    end
  end
end
