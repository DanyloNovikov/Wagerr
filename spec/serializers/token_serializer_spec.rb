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

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "with USDC token (6 decimals)" do
    let(:usdc) { create(:token, :usdc) }

    it "serializes decimals as 6" do
      result = described_class.new(usdc).as_json
      expect(result[:decimals]).to eq(6)
    end

    it "serializes code as USDC" do
      result = described_class.new(usdc).as_json
      expect(result[:code]).to eq("USDC")
    end
  end

  describe "token without logo_url" do
    let(:no_logo) { create(:token, logo_url: nil) }

    it "serializes logo_url as nil" do
      result = described_class.new(no_logo).as_json
      expect(result[:logo_url]).to be_nil
    end
  end

  describe "#compact values" do
    it "returns correct contract_address" do
      result = serializer.compact
      expect(result[:contract_address]).to eq(token.contract_address)
    end

    it "returns correct code" do
      result = serializer.compact
      expect(result[:code]).to eq(token.code)
    end
  end
end
