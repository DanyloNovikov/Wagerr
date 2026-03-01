# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::NonceGenerator do
  describe "#call" do
    it "creates a new user if address doesn't exist" do
      result = described_class.new(starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7").call

      expect(result[:user]).to be_persisted
      expect(result[:nonce_message]).to start_with("starkzeal:")
    end

    it "returns existing user if address exists" do
      user = create(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")

      result = described_class.new(starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7").call

      expect(result[:user].id).to eq(user.id)
    end

    it "downcases address" do
      result = described_class.new(starknet_address: "0x049D36570D4E46F48E99674BD3FCC84644DDD6B96F7C741B1562B82F9E004DC7").call

      expect(result[:user].starknet_address).to eq("0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
    end
  end
end
