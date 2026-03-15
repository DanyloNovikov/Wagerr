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

  describe "defaults" do
    it "defaults status to pending" do
      verification = described_class.new
      expect(verification.status).to eq("pending")
    end
  end

  describe "optional fields" do
    let(:verification) { create(:verification) }

    it "stores and retrieves source" do
      verification.update!(source: "chess_com_api")
      expect(verification.reload.source).to eq("chess_com_api")
    end

    it "stores and retrieves error_message" do
      verification.update!(error_message: "API timeout")
      expect(verification.reload.error_message).to eq("API timeout")
    end

    it "stores and retrieves raw_ai_response" do
      verification.update!(raw_ai_response: '{"game":"data"}')
      expect(verification.reload.raw_ai_response).to eq('{"game":"data"}')
    end

    it "stores and retrieves winner_detected" do
      verification.update!(winner_detected: "Magnus")
      expect(verification.reload.winner_detected).to eq("Magnus")
    end

    it "stores and retrieves verified_at" do
      now = Time.current
      verification.update!(verified_at: now)
      expect(verification.reload.verified_at).to be_within(1.second).of(now)
    end
  end

  describe "multiple verifications per match" do
    it "allows multiple verifications for the same match" do
      match = create(:match)
      v1 = create(:verification, match: match, status: "rejected")
      v2 = create(:verification, :confirmed, match: match)
      expect(match.verifications.count).to eq(2)
      expect(match.verifications).to include(v1, v2)
    end
  end
end
