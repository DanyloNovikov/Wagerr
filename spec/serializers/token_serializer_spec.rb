# frozen_string_literal: true

require "rails_helper"

RSpec.describe TokenSerializer do
  subject(:serializer) { described_class.new(token) }

  let!(:token) { create(:token) }


  describe "#as_json" do
    subject(:result) { serializer.as_json }

    it "includes the expected keys" do
      expect(result.keys).to contain_exactly(:id, :code, :symbol, :decimals, :logo_url, :contract_address)
    end

    it "serializes the id" do
      expect(result[:id]).to eq(token.id)
    end

    it "serializes the code" do
      expect(result[:code]).to eq("STRK")
    end

    it "serializes the symbol" do
      expect(result[:symbol]).to eq("STRK")
    end

    it "serializes the decimals" do
      expect(result[:decimals]).to eq(18)
    end

    it "serializes the logo_url" do
      expect(result[:logo_url]).to eq(token.logo_url)
    end

    it "serializes the contract_address" do
      expect(result[:contract_address]).to eq(token.contract_address)
    end
  end

  describe "#compact" do
    subject(:result) { serializer.compact }

    it "includes only code, symbol, decimals, and contract_address" do
      expect(result.keys).to contain_exactly(:code, :symbol, :decimals, :contract_address)
    end

    it "does not include id or logo_url" do
      expect(result).not_to have_key(:id)
      expect(result).not_to have_key(:logo_url)
    end

    it "serializes decimals correctly" do
      expect(result[:decimals]).to eq(18)
    end
  end

  describe ".many" do
    let!(:eth_token) { create(:token, :eth) }

    it "returns an array of serialized hashes" do
      result = described_class.many([ token, eth_token ])
      codes = result.map { |h| h[:code] }
      expect(codes).to contain_exactly("STRK", "ETH")
    end
  end
end
