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

  before do
    allow(GameDefaultUpdater).to receive(:call)
    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
  end

  describe "#call" do
    it "adds challenger and transitions to pending_deposits" do
      result = described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(result).to be_pending_deposits
    end

    it "creates a MatchPlayer with challenger role" do
      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(match.match_players.find_by(role: "challenger").user).to eq(challenger)
    end

    it "stores the provided in_game_name on the MatchPlayer" do
      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(match.match_players.find_by(role: "challenger").in_game_name).to eq("Challenger#456")
    end

    it "stores profile_data on the MatchPlayer when provided" do
      profile = { "tag" => "#ABCDEF", "level" => 13 }

      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456", profile_data: profile
      ).call

      expect(match.match_players.find_by(role: "challenger").profile_data).to eq(profile)
    end

    it "calls GameDefaultUpdater with the challenger, game, and in_game_name" do
      expect(GameDefaultUpdater).to receive(:call).with(
        user: challenger, game: game, in_game_name: "Challenger#456"
      )

      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call
    end

    it "calls broadcast_lobby_remove on the match" do
      expect_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance

      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call
    end

    it "calls broadcast_match_content on the match" do
      expect_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance

      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call
    end

    it "transitions the match to pending_deposits (verifying lock prevents double-join)" do
      result = described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(result.reload).to be_pending_deposits
    end

    it "raises ValidationError if user is the creator" do
      expect {
        described_class.new(
          user: creator, match: match, in_game_name: "SamePerson"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises ValidationError if match is not in waiting state" do
      match.join_match!

      expect {
        described_class.new(
          user: challenger, match: match, in_game_name: "Late"
        ).call
      }.to raise_error(BaseValidator::ValidationError, /just joined/)
    end

    it "returns the match" do
      result = described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(result).to eq(match)
    end

    it "defaults challenger deposited to false" do
      described_class.new(
        user: challenger, match: match, in_game_name: "Challenger#456"
      ).call

      expect(match.match_players.find_by(role: "challenger").deposited).to be false
    end

    context "when deposit_tx_hash is provided" do
      let(:tx_hash) { "0xdeadbeef123" }

      before { allow(ConfirmDepositJob).to receive(:perform_later) }

      it "persists deposit_tx_hash on the challenger MatchPlayer" do
        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456",
          deposit_tx_hash: tx_hash
        ).call

        expect(match.match_players.find_by(role: "challenger").deposit_tx_hash).to eq(tx_hash)
      end

      it "enqueues ConfirmDepositJob with match id, user id, and tx_hash" do
        expect(ConfirmDepositJob).to receive(:perform_later).with(match.id, challenger.id, tx_hash)

        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456",
          deposit_tx_hash: tx_hash
        ).call
      end
    end

    context "when deposit_tx_hash is not provided" do
      it "does not enqueue ConfirmDepositJob" do
        expect(ConfirmDepositJob).not_to receive(:perform_later)

        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call
      end

      it "leaves deposit_tx_hash nil on the challenger MatchPlayer" do
        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call

        expect(match.match_players.find_by(role: "challenger").deposit_tx_hash).to be_nil
      end
    end

    context "when GameDefaultUpdater raises a StandardError" do
      before do
        allow(GameDefaultUpdater).to receive(:call).and_raise(StandardError, "API timeout")
      end

      it "still returns the match successfully" do
        result = described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call

        expect(result).to eq(match)
      end

      it "still calls broadcast_lobby_remove" do
        expect_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance

        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call
      end

      it "still calls broadcast_match_content" do
        expect_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance

        described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call
      end

      it "still transitions the match to pending_deposits" do
        result = described_class.new(
          user: challenger, match: match, in_game_name: "Challenger#456"
        ).call

        expect(result).to be_pending_deposits
      end
    end

    it "raises ValidationError if user is banned" do
      challenger.update!(banned: true)

      expect {
        described_class.new(
          user: challenger, match: match, in_game_name: "Banned#456"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises ValidationError if in_game_name is blank" do
      expect {
        described_class.new(
          user: challenger, match: match, in_game_name: ""
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises when match is already full" do
      create(:match_player, match: match, user: create(:user), role: "challenger")
      match.join_match!

      expect {
        described_class.new(
          user: challenger, match: match, in_game_name: "Third#789"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end
  end
end
