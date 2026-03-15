# frozen_string_literal: true

require "rails_helper"

RSpec.describe JwtSecret do
  describe ".key" do
    it "returns the Rails application secret_key_base" do
      expect(described_class.key).to eq(Rails.application.secret_key_base)
    end

    it "returns a non-empty string" do
      expect(described_class.key).to be_a(String).and be_present
    end

    it "returns the same value on successive calls" do
      expect(described_class.key).to eq(described_class.key)
    end

    it "is at least 64 characters long" do
      expect(described_class.key.length).to be >= 64
    end
  end
end
