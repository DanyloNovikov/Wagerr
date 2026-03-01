# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::TokenIssuer do
  describe "#call" do
    it "returns a JWT token" do
      user = create(:user)
      token = described_class.new(user: user).call

      expect(token).to be_a(String)
      expect(token.split(".").length).to eq(3)
    end

    it "encodes user_id in the token" do
      user = create(:user)
      token = described_class.new(user: user).call
      decoded = JWT.decode(token, Rails.application.secret_key_base, true, algorithm: "HS256").first

      expect(decoded["user_id"]).to eq(user.id)
    end
  end
end
