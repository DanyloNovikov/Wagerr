# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::TokenDecoder do
  describe "#call" do
    it "decodes a valid token" do
      user = create(:user)
      token = Auth::TokenIssuer.new(user: user).call
      decoded = described_class.new(token: token).call

      expect(decoded[:user_id]).to eq(user.id)
    end

    it "raises on invalid token" do
      expect {
        described_class.new(token: "invalid.token.here").call
      }.to raise_error(JWT::DecodeError)
    end
  end
end
