# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentParticipant, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:tournament) }
    it { is_expected.to belong_to(:user) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:in_game_name) }

    it "validates uniqueness of user_id scoped to tournament_id" do
      tournament = create(:tournament)
      user = create(:user)
      create(:tournament_participant, tournament: tournament, user: user)

      duplicate = build(:tournament_participant, tournament: tournament, user: user)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:user_id]).to include("already registered for this tournament")
    end

    it "allows the same user to participate in different tournaments" do
      user = create(:user)
      tournament_a = create(:tournament)
      tournament_b = create(:tournament)

      create(:tournament_participant, tournament: tournament_a, user: user)
      participant_b = build(:tournament_participant, tournament: tournament_b, user: user)

      expect(participant_b).to be_valid
    end

    it "allows different users to participate in the same tournament" do
      tournament = create(:tournament)
      user_a = create(:user)
      user_b = create(:user)

      create(:tournament_participant, tournament: tournament, user: user_a)
      participant_b = build(:tournament_participant, tournament: tournament, user: user_b)

      expect(participant_b).to be_valid
    end

    it "rejects blank in_game_name" do
      participant = build(:tournament_participant, in_game_name: "")
      expect(participant).not_to be_valid
    end
  end

  describe "defaults" do
    it "defaults deposited to false" do
      participant = described_class.new
      expect(participant.deposited).to be false
    end

    it "defaults seed to nil" do
      participant = described_class.new
      expect(participant.seed).to be_nil
    end

    it "defaults eliminated_at_round to nil" do
      participant = described_class.new
      expect(participant.eliminated_at_round).to be_nil
    end
  end

  describe "optional fields" do
    let(:participant) { create(:tournament_participant) }

    it "can set and read seed" do
      participant.update!(seed: 3)
      expect(participant.reload.seed).to eq(3)
    end

    it "can set and read eliminated_at_round" do
      participant.update!(eliminated_at_round: 2)
      expect(participant.reload.eliminated_at_round).to eq(2)
    end

    it "can set and read deposit_tx_hash" do
      participant.update!(deposit_tx_hash: "0xdeposit123")
      expect(participant.reload.deposit_tx_hash).to eq("0xdeposit123")
    end

    it "can mark as deposited" do
      participant.update!(deposited: true)
      expect(participant.reload.deposited).to be true
    end
  end
end
