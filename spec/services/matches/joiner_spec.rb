# frozen_string_literal: true

require "rails_helper"

RSpec.describe Matches::Joiner do
  let(:creator) { create(:user) }
  let(:challenger) { create(:user) }
  let(:game) { create(:game) }
  let(:match) do
    m = create(:match, game: game)
    create(:match_player, match: m, user: creator, role: "creator", deposited: true)
    m
  end

  describe "#call" do
    it "adds challenger and transitions to pending_deposits" do
      result = described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(result).to be_pending_deposits
      expect(result.match_players.count).to eq(2)
      expect(result.match_players.find_by(role: "challenger").user).to eq(challenger)
    end

    it "raises if user is the creator" do
      expect {
        described_class.new(
          user: creator, match: match, in_game_name: "SamePerson"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises if match is not waiting" do
      match.join_match!

      expect {
        described_class.new(
          user: challenger, match: match, in_game_name: "Late"
        ).call
      }.to raise_error(AASM::InvalidTransition)
    end
  end
end
