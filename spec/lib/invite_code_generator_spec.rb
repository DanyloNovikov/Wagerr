# frozen_string_literal: true

require "rails_helper"

RSpec.describe InviteCodeGenerator do
  # ---------------------------------------------------------------------------
  # CODE_FORMAT constant
  # ---------------------------------------------------------------------------

  describe "CODE_FORMAT" do
    subject(:re) { described_class::CODE_FORMAT }

    it "matches exactly 8 uppercase alphanumeric characters" do
      expect(re).to match("ABCD1234")
    end

    it "matches a code composed entirely of digits" do
      expect(re).to match("12345678")
    end

    it "matches a code composed entirely of uppercase letters" do
      expect(re).to match("ABCDEFGH")
    end

    it "rejects lowercase letters" do
      expect(re).not_to match("abcd1234")
    end

    it "rejects a code shorter than 8 characters" do
      expect(re).not_to match("ABCD123")
    end

    it "rejects a code longer than 8 characters" do
      expect(re).not_to match("ABCD12345")
    end

    it "rejects an empty string" do
      expect(re).not_to match("")
    end

    it "rejects codes containing special characters" do
      expect(re).not_to match("ABCD-123")
    end
  end

  # ---------------------------------------------------------------------------
  # .generate_unique
  # ---------------------------------------------------------------------------

  describe ".generate_unique" do
    # Use the Match model as a real model_class (it has an invite_code column).

    it "returns an 8-character uppercase alphanumeric string" do
      code = described_class.generate_unique(Match)
      expect(code).to match(described_class::CODE_FORMAT)
    end

    it "returns a code that does not already exist in the model table" do
      code = described_class.generate_unique(Match)
      expect(Match.exists?(invite_code: code)).to be false
    end

    it "retries until a unique code is found when a collision occurs" do
      # Force two collisions then allow a unique code on the third attempt.
      collision_code = "AAAAAAAA"
      unique_code = "BBBBBBBB"

      allow(SecureRandom).to receive(:alphanumeric).with(8)
        .and_return(collision_code, collision_code, unique_code)

      # Make it look like collision_code already exists.
      allow(Match).to receive(:exists?).with(invite_code: "AAAAAAAA").and_return(true)
      allow(Match).to receive(:exists?).with(invite_code: "BBBBBBBB").and_return(false)

      result = described_class.generate_unique(Match)
      expect(result).to eq(unique_code)
    end

    it "returns immediately when the first candidate is unique" do
      expect(SecureRandom).to receive(:alphanumeric).with(8).once.and_call_original
      described_class.generate_unique(Match)
    end
  end
end
