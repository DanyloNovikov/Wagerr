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
  end
end
