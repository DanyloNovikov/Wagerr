# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentParticipantSerializer do
  subject(:serializer) { described_class.new(participant) }

  let(:user) { create(:user, nickname: "SeedOne") }
  let(:tournament) { create(:tournament, :registration) }
  let(:participant) do
    create(:tournament_participant, tournament: tournament, user: user,
           in_game_name: "SeedOne#CR", seed: 1, eliminated_at_round: nil)
  end


  describe "#as_json" do
    subject(:result) { serializer.as_json }

    it "includes the expected keys" do
      expect(result.keys).to contain_exactly(:id, :user, :in_game_name, :seed, :eliminated_at_round)
    end

    it "serializes the id" do
      expect(result[:id]).to eq(participant.id)
    end

    it "serializes the in_game_name" do
      expect(result[:in_game_name]).to eq("SeedOne#CR")
    end

    it "serializes the seed" do
      expect(result[:seed]).to eq(1)
    end

    it "serializes eliminated_at_round as nil when not eliminated" do
      expect(result[:eliminated_at_round]).to be_nil
    end

    it "serializes eliminated_at_round when set" do
      participant.update!(eliminated_at_round: 2)
      expect(serializer.as_json[:eliminated_at_round]).to eq(2)
    end

    it "includes a nested user hash with id and display_name" do
      expect(result[:user]).to eq({ id: user.id, display_name: user.display_name })
    end
  end

  describe ".many" do
    let(:user2) { create(:user, nickname: "SeedTwo") }
    let(:participant2) do
      create(:tournament_participant, tournament: tournament, user: user2,
             in_game_name: "SeedTwo#CR", seed: 2)
    end

    it "returns an array of serialized hashes" do
      result = described_class.many([ participant, participant2 ])
      seeds = result.map { |h| h[:seed] }
      expect(seeds).to contain_exactly(1, 2)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "user without nickname" do
    let(:no_nick) { create(:user, nickname: nil) }
    let(:participant) do
      create(:tournament_participant, tournament: tournament, user: no_nick,
             in_game_name: "NoNick#CR", seed: 3)
    end

    it "uses abbreviated address as display_name" do
      result = described_class.new(participant).as_json
      expect(result[:user][:display_name]).to eq(no_nick.abbreviated_address)
    end
  end

  describe "seed nil" do
    let(:participant) do
      create(:tournament_participant, tournament: tournament, user: user,
             in_game_name: "Unseeded", seed: nil)
    end

    it "serializes seed as nil" do
      result = described_class.new(participant).as_json
      expect(result[:seed]).to be_nil
    end
  end

  describe "does not expose starknet_address" do
    it "user hash contains only id and display_name" do
      result = serializer.as_json
      expect(result[:user].keys).to contain_exactly(:id, :display_name)
    end
  end
end
