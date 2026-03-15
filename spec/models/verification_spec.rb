# frozen_string_literal: true

require "rails_helper"

RSpec.describe Verification, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:status) }
    it { is_expected.to validate_inclusion_of(:status).in_array(%w[pending processing confirmed rejected error]) }
    it { is_expected.to validate_numericality_of(:confidence_score).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100).allow_nil }
  end

  describe "associations" do
    it { is_expected.to belong_to(:match) }
    it { is_expected.to belong_to(:winner_user).class_name("User").optional }
  end

  describe "status inclusion" do
    %w[pending processing confirmed rejected error].each do |valid_status|
      it "accepts '#{valid_status}' as a valid status" do
        # confirmed requires winner_user per DB constraint — use the :confirmed trait
        verification = valid_status == "confirmed" ? build(:verification, :confirmed) : build(:verification, status: valid_status)

        expect(verification).to be_valid
      end
    end

    it "rejects an unrecognised status value" do
      verification = build(:verification, status: "unknown")

      expect(verification).not_to be_valid
      expect(verification.errors[:status]).to be_present
    end
  end

  describe "confidence_score boundaries" do
    it "accepts a score of 0" do
      verification = build(:verification, confidence_score: 0)

      expect(verification).to be_valid
    end

    it "accepts a score of 100" do
      verification = build(:verification, confidence_score: 100)

      expect(verification).to be_valid
    end

    it "accepts nil confidence_score" do
      verification = build(:verification, confidence_score: nil)

      expect(verification).to be_valid
    end

    it "rejects a score above 100" do
      verification = build(:verification, confidence_score: 100.01)

      expect(verification).not_to be_valid
      expect(verification.errors[:confidence_score]).to be_present
    end

    it "rejects a negative score" do
      verification = build(:verification, confidence_score: -0.01)

      expect(verification).not_to be_valid
      expect(verification.errors[:confidence_score]).to be_present
    end
  end

  describe "winner_user association" do
    it "is valid without a winner_user" do
      verification = build(:verification, winner_user: nil)

      expect(verification).to be_valid
    end

    it "is valid with a winner_user" do
      winner = create(:user)
      verification = build(:verification, winner_user: winner)

      expect(verification).to be_valid
    end
  end
end
