# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchPlayerSerializer do
  subject(:serializer) { described_class.new(match_player) }

  let(:user) { create(:user, nickname: "TopPlayer") }
  let(:match) { create(:match) }
  let(:match_player) do
    create(:match_player, match: match, user: user, role: "creator",
           in_game_name: "TopPlayer#1234", result: "win")
  end


  describe "#as_json" do
    subject(:result) { serializer.as_json }

    it "includes the expected keys" do
      expect(result.keys).to contain_exactly(:role, :in_game_name, :result, :user)
    end

    it "serializes the role" do
      expect(result[:role]).to eq("creator")
    end

    it "serializes the in_game_name" do
      expect(result[:in_game_name]).to eq("TopPlayer#1234")
    end

    it "serializes the result" do
      expect(result[:result]).to eq("win")
    end

    it "includes a nested user hash" do
      expect(result[:user]).to include(:id, :display_name)
      expect(result[:user]).not_to have_key(:starknet_address)
    end

    it "serializes the user id" do
      expect(result[:user][:id]).to eq(user.id)
    end

    it "serializes the user display_name" do
      expect(result[:user][:display_name]).to eq(user.display_name)
    end

    it "does not include starknet_address" do
      expect(result[:user]).not_to have_key(:starknet_address)
    end

    context "when result is nil" do
      let(:match_player) do
        create(:match_player, match: match, user: user, role: "challenger",
               in_game_name: "Pending", result: nil)
      end

      it "serializes result as nil" do
        expect(result[:result]).to be_nil
      end
    end
  end

  describe ".many" do
    let(:user2) { create(:user, nickname: "Rival") }
    let(:challenger_mp) do
      create(:match_player, match: match, user: user2, role: "challenger",
             in_game_name: "Rival#5678")
    end

    it "returns an array of serialized match_player hashes" do
      result = described_class.many([ match_player, challenger_mp ])
      roles = result.map { |h| h[:role] }
      expect(roles).to contain_exactly("creator", "challenger")
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "result values" do
    %w[loss draw].each do |result_val|
      it "serializes #{result_val} result" do
        mp = create(:match_player, match: match, user: create(:user),
                    role: "challenger", in_game_name: "Test", result: result_val)
        result = described_class.new(mp).as_json
        expect(result[:result]).to eq(result_val)
      end
    end
  end

  describe "user without nickname" do
    let(:no_nick_user) { create(:user, nickname: nil) }
    let(:mp) do
      create(:match_player, match: match, user: no_nick_user,
             role: "creator", in_game_name: "NoNick")
    end

    it "uses abbreviated address as display_name" do
      result = described_class.new(mp).as_json
      expect(result[:user][:display_name]).to eq(no_nick_user.abbreviated_address)
    end
  end
end
