# frozen_string_literal: true

require "rails_helper"

RSpec.describe Token, type: :model do
  describe "validations" do
    subject { build(:token) }

    it { is_expected.to validate_presence_of(:code) }
    it { is_expected.to validate_uniqueness_of(:code).scoped_to(:chain_id) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:symbol) }
    it { is_expected.to validate_presence_of(:decimals) }
    it { is_expected.to validate_presence_of(:contract_address) }

    it "validates contract address format" do
      token = build(:token, contract_address: "invalid")
      expect(token).not_to be_valid
      expect(token.errors[:contract_address]).to include("must be a valid Starknet address")
    end

    it "downcases contract address" do
      token = build(:token, contract_address: "0x04718F5A0FC34CC1AF16A1CDEE98FFB20C31F5CD61D6AB07201858F4287C938D")
      token.valid?
      expect(token.contract_address).to eq("0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d")
    end

    it "validates uniqueness of contract_address scoped to chain" do
      chain = create(:chain)
      create(:token, chain: chain)
      duplicate = build(:token, chain: chain, code: "STRK2",
                                contract_address: "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:contract_address]).to include("has already been taken")
    end

    it "allows the same contract_address on a different chain" do
      chain1 = create(:chain, network: "sepolia")
      chain2 = create(:chain, network: "mainnet")
      create(:token, chain: chain1, contract_address: "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d")
      duplicate = build(:token, chain: chain2, contract_address: "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d")
      expect(duplicate).to be_valid
    end

    it "accepts a valid https logo_url" do
      token = build(:token, logo_url: "https://example.com/logo.png")
      expect(token).to be_valid
    end

    it "accepts a valid http logo_url" do
      token = build(:token, logo_url: "http://example.com/logo.png")
      expect(token).to be_valid
    end

    it "rejects a logo_url that is not an http/https URL" do
      token = build(:token, logo_url: "ftp://example.com/logo.png")
      expect(token).not_to be_valid
      expect(token.errors[:logo_url]).to be_present
    end

    it "allows a blank logo_url" do
      token = build(:token, logo_url: nil)
      expect(token).to be_valid
    end

    it "validates decimals is an integer" do
      token = build(:token, decimals: 1.5)
      expect(token).not_to be_valid
    end

    it "rejects negative decimals" do
      token = build(:token, decimals: -1)
      expect(token).not_to be_valid
    end

    it "accepts zero decimals" do
      token = build(:token, decimals: 0)
      expect(token).to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to belong_to(:chain) }
    it { is_expected.to have_many(:matches).dependent(:restrict_with_error) }
  end

  describe "scopes" do
    let!(:chain) { create(:chain, :active) }
    let!(:strk) { create(:token, chain: chain) }
    let!(:eth) { create(:token, :eth, chain: chain) }
    let!(:usdc) { create(:token, :usdc, chain: chain) }
    let!(:inactive) { create(:token, :inactive, chain: chain) }

    describe ".active" do
      it "returns only active tokens" do
        expect(described_class.active).to include(strk, eth, usdc)
        expect(described_class.active).not_to include(inactive)
      end
    end

    describe ".available" do
      it "returns active tokens for the current chain" do
        allow(Chain).to receive(:current).and_return(chain)
        available = described_class.available
        expect(available).to include(strk, eth, usdc)
        expect(available).not_to include(inactive)
      end

      it "excludes tokens from a different chain" do
        other_chain = create(:chain, network: "mainnet")
        other_token = create(:token, chain: other_chain, code: "OTHER",
                                     contract_address: "0x0000000000000000000000000000000000000000000000000000000000000002")
        allow(Chain).to receive(:current).and_return(chain)
        expect(described_class.available).not_to include(other_token)
      end
    end
  end

  describe "#to_currency_hash" do
    it "returns a hash compatible with the old SUPPORTED_CURRENCIES format" do
      token = build(:token)
      hash = token.to_currency_hash
      expect(hash[:name]).to eq("Starknet Token")
      expect(hash[:symbol]).to eq("STRK")
      expect(hash[:decimals]).to eq(18)
      expect(hash[:contract_address]).to be_present
      expect(hash[:logo_url]).to be_present
    end

    it "includes icon as the first character of symbol" do
      token = build(:token, symbol: "ETH")
      expect(token.to_currency_hash[:icon]).to eq("E")
    end
  end

  describe "defaults" do
    it "defaults active to true" do
      token = described_class.new
      expect(token.active).to be true
    end

    it "defaults decimals to 18" do
      token = described_class.new
      expect(token.decimals).to eq(18)
    end

    it "defaults position to 0" do
      token = described_class.new
      expect(token.position).to eq(0)
    end
  end

  describe ".ordered scope" do
    let!(:chain) { create(:chain, :active) }

    it "orders by position asc then code asc" do
      t3 = create(:token, chain: chain, code: "ZZZ", position: 0,
                   contract_address: "0x0000000000000000000000000000000000000000000000000000000000000003")
      t1 = create(:token, chain: chain, code: "AAA", position: 0,
                   contract_address: "0x0000000000000000000000000000000000000000000000000000000000000001")
      t2 = create(:token, chain: chain, code: "BBB", position: 1,
                   contract_address: "0x0000000000000000000000000000000000000000000000000000000000000002")

      expect(described_class.ordered.to_a).to eq([ t1, t3, t2 ])
    end
  end

  describe "coingecko_id" do
    it "allows setting an optional coingecko_id" do
      token = build(:token, coingecko_id: "starknet")
      expect(token).to be_valid
      expect(token.coingecko_id).to eq("starknet")
    end

    it "allows nil coingecko_id" do
      token = build(:token, coingecko_id: nil)
      expect(token).to be_valid
    end
  end
end
