# frozen_string_literal: true

require "rails_helper"

RSpec.describe Matches::Creator do
  let(:user) { create(:user) }
  let(:game) { create(:game) }
  let!(:token) { create(:token) }

  describe "#call" do
    it "creates a persisted waiting match with correct token" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call

      expect(match).to be_persisted
      expect(match).to be_waiting
      expect(match.token).to eq(token)
    end

    it "creates a creator player for the match" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call

      expect(match.match_players.count).to eq(1)
      expect(match.match_players.first.role).to eq("creator")
      expect(match.match_players.first.user).to eq(user)
    end

    it "accepts token object directly" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        token: token
      ).call

      expect(match.token).to eq(token)
    end

    it "raises if user is banned" do
      user.update!(banned: true)

      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises if trust score is too low" do
      user.update!(trust_score: 5)

      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises if token not found" do
      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "NONEXISTENT"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end
  end
end
