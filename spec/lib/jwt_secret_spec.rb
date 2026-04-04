# frozen_string_literal: true

require "rails_helper"

RSpec.describe JwtSecret do
  describe ".key" do
    it "returns a derived key, not the raw secret_key_base" do
      expect(described_class.key).not_to eq(Rails.application.secret_key_base)
    end

    it "returns a non-empty string" do
      expect(described_class.key).to be_a(String).and be_present
    end

    it "returns the same value on successive calls" do
      expect(described_class.key).to eq(described_class.key)
    end

    it "is exactly 32 bytes long" do
      expect(described_class.key.length).to eq(32)
    end
  end
end
