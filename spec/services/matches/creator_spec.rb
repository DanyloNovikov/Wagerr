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

    context "when private_match is false" do
      it "creates a public match" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: false
        ).call

        expect(match.private).to be(false)
      end

      it "does not generate an invite code" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: false
        ).call

        expect(match.invite_code).to be_nil
      end
    end

    context "when private_match is true" do
      let(:private_match_call) do
        described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: true
        ).call
      end

      it "creates a private match" do
        expect(private_match_call.private).to be(true)
      end

      it "generates an 8-character alphanumeric uppercase invite code" do
        expect(private_match_call.invite_code).to match(/\A[A-Z0-9]{8}\z/)
      end

      it "persists the invite code" do
        match = private_match_call

        expect(match.reload.invite_code).to be_present
      end

      it "creates the match in waiting state" do
        expect(private_match_call).to be_waiting
      end

      it "creates a creator match player" do
        match = private_match_call

        expect(match.match_players.first.role).to eq("creator")
        expect(match.match_players.first.user).to eq(user)
      end
    end

    context "when private_match defaults" do
      it "creates a public match when private_match param is omitted" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call

        expect(match.private).to be(false)
        expect(match.invite_code).to be_nil
      end
    end
  end
end
