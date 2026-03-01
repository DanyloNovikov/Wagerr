# frozen_string_literal: true

require "rails_helper"

RSpec.describe Token, type: :model do
  describe "validations" do
    subject { build(:token) }

    it { is_expected.to validate_presence_of(:code) }
    it { is_expected.to validate_uniqueness_of(:code) }
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:symbol) }
    it { is_expected.to validate_presence_of(:decimals) }
    it { is_expected.to validate_presence_of(:contract_address) }
    it { is_expected.to validate_inclusion_of(:network).in_array(%w[all mainnet sepolia]) }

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
  end

  describe "associations" do
    it { is_expected.to have_many(:matches).dependent(:restrict_with_error) }
  end

  describe "scopes" do
    let!(:strk) { create(:token) }
    let!(:eth) { create(:token, :eth) }
    let!(:usdc) { create(:token, :usdc) }
    let!(:inactive) { create(:token, :inactive) }

    describe ".active" do
      it "returns only active tokens" do
        expect(described_class.active).to include(strk, eth, usdc)
        expect(described_class.active).not_to include(inactive)
      end
    end

    describe ".for_network" do
      it "returns tokens for given network plus 'all'" do
        expect(described_class.for_network("sepolia")).to include(strk, eth)
        expect(described_class.for_network("sepolia")).not_to include(usdc)
      end

      it "returns mainnet tokens on mainnet" do
        expect(described_class.for_network("mainnet")).to include(strk, eth, usdc)
      end
    end

    describe ".available" do
      it "returns active tokens for current network" do
        allow(described_class).to receive(:current_network).and_return("sepolia")
        available = described_class.available
        expect(available).to include(strk, eth)
        expect(available).not_to include(usdc, inactive)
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
  end
end
