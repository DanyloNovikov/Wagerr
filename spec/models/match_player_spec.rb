# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchPlayer, type: :model do
  describe "validations" do
    subject { build(:match_player) }

    it { is_expected.to validate_presence_of(:role) }
    it { is_expected.to validate_inclusion_of(:role).in_array(%w[creator challenger]) }
    it { is_expected.to validate_inclusion_of(:result).in_array(%w[win loss draw]).allow_nil }
    it { is_expected.to validate_presence_of(:in_game_name) }
    it { is_expected.to validate_uniqueness_of(:user_id).scoped_to(:match_id).with_message("already joined this match") }
  end

  describe "associations" do
    it { is_expected.to belong_to(:match) }
    it { is_expected.to belong_to(:user) }
  end

  describe "callbacks" do
    it "sets joined_at on creation" do
      mp = create(:match_player)
      expect(mp.joined_at).to be_present
    end

    it "does not overwrite an existing joined_at value" do
      existing_time = 1.hour.ago
      mp = create(:match_player, joined_at: existing_time)

      expect(mp.joined_at).to be_within(1.second).of(existing_time)
    end
  end

  describe "deposited default" do
    it "defaults deposited to false" do
      mp = create(:match_player)

      expect(mp.deposited).to be(false)
    end

    it "can be set to true via the :deposited trait" do
      mp = create(:match_player, :deposited)

      expect(mp.deposited).to be(true)
    end
  end

  describe "defaults" do
    it "defaults role to challenger" do
      mp = described_class.new
      expect(mp.role).to eq("challenger")
    end

    it "defaults profile_data to empty hash" do
      mp = described_class.new
      expect(mp.profile_data).to eq({})
    end

    it "defaults result to nil" do
      mp = create(:match_player)
      expect(mp.result).to be_nil
    end
  end

  describe "deposit_tx_hash" do
    it "can be set and cleared" do
      mp = create(:match_player, deposit_tx_hash: "0xabc123")
      expect(mp.deposit_tx_hash).to eq("0xabc123")

      mp.update!(deposit_tx_hash: nil)
      expect(mp.reload.deposit_tx_hash).to be_nil
    end
  end

  describe "result values" do
    %w[win loss draw].each do |result_value|
      it "accepts '#{result_value}' as a valid result" do
        mp = build(:match_player, result: result_value)
        expect(mp).to be_valid
      end
    end

    it "rejects an invalid result value" do
      mp = build(:match_player, result: "forfeit")
      expect(mp).not_to be_valid
    end
  end

  describe "uniqueness" do
    it "prevents the same user from joining the same match twice" do
      mp = create(:match_player)
      duplicate = build(:match_player, match: mp.match, user: mp.user)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:user_id]).to include("already joined this match")
    end

    it "allows the same user in different matches" do
      mp1 = create(:match_player)
      mp2 = build(:match_player, user: mp1.user)
      expect(mp2).to be_valid
    end
  end
end
