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
end
