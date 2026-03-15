# frozen_string_literal: true

require "rails_helper"

RSpec.describe Chain, type: :model do
  describe "validations" do
    subject { build(:chain) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:network) }
    it { is_expected.to validate_uniqueness_of(:network) }
    it { is_expected.to validate_inclusion_of(:network).in_array(%w[mainnet sepolia]) }
    it { is_expected.to validate_presence_of(:chain_id) }
    it { is_expected.to validate_presence_of(:rpc_url) }

    it "validates escrow_contract_address format when present" do
      chain = build(:chain, escrow_contract_address: "invalid")
      expect(chain).not_to be_valid
      expect(chain.errors[:escrow_contract_address]).to include("must be a valid Starknet address")
    end

    it "allows blank escrow_contract_address" do
      chain = build(:chain, escrow_contract_address: nil)
      expect(chain).to be_valid
    end

    it "prevents multiple active chains" do
      create(:chain, :active)
      second = build(:chain, :mainnet, active: true)
      expect(second).not_to be_valid
      expect(second.errors[:active]).to be_present
    end

    it "allows reactivating after deactivating" do
      first = create(:chain, :active)
      first.update!(active: false)
      second = build(:chain, :mainnet, active: true)
      expect(second).to be_valid
    end
  end

  describe ".current" do
    it "returns the active chain" do
      create(:chain)
      active = create(:chain, :mainnet, :active)
      expect(described_class.current).to eq(active)
    end

    it "falls back to network from ENV when no active chain" do
      sepolia = create(:chain, active: false)
      expect(described_class.current).to eq(sepolia)
    end
  end

  describe ".current_chain_id" do
    it "returns chain_id of active chain" do
      create(:chain, :active)
      expect(described_class.current_chain_id).to eq("SN_SEPOLIA")
    end

    it "falls back when no chains exist" do
      expect(described_class.current_chain_id).to eq("SN_SEPOLIA")
    end
  end

  describe ".current_network" do
    it "returns network of active chain" do
      create(:chain, :mainnet, :active)
      expect(described_class.current_network).to eq("mainnet")
    end

    it "falls back to ENV" do
      expect(described_class.current_network).to eq("sepolia")
    end
  end

  describe ".current_rpc_url" do
    it "returns the rpc_url of the active chain" do
      chain = create(:chain, :active, rpc_url: "https://rpc.example.com")
      expect(described_class.current_rpc_url).to eq(chain.rpc_url)
    end

    it "falls back to STARKNET_RPC_URL env var when no active chain exists" do
      stub_const("ENV", ENV.to_h.merge("STARKNET_RPC_URL" => "https://env-rpc.example.com"))

      expect(described_class.current_rpc_url).to eq("https://env-rpc.example.com")
    end

    it "returns nil when no active chain and env var is not set" do
      stub_const("ENV", ENV.to_h.except("STARKNET_RPC_URL"))

      expect(described_class.current_rpc_url).to be_nil
    end
  end

  describe ".current_oracle_wallet_address" do
    it "returns the oracle_wallet_address of the active chain" do
      oracle_address = "0x0329640ec430a9940ce780b217193708aab515c534ed1bc1442b5a2e9eaa300d"
      chain = create(:chain, :active, oracle_wallet_address: oracle_address)

      expect(described_class.current_oracle_wallet_address).to eq(chain.oracle_wallet_address)
    end

    it "falls back to ORACLE_WALLET_ADDRESS env var when no active chain exists" do
      env_address = "0x0000000000000000000000000000000000000000000000000000000000000abc"
      stub_const("ENV", ENV.to_h.merge("ORACLE_WALLET_ADDRESS" => env_address))

      expect(described_class.current_oracle_wallet_address).to eq(env_address)
    end

    it "returns nil when no active chain and env var is not set" do
      stub_const("ENV", ENV.to_h.except("ORACLE_WALLET_ADDRESS"))

      expect(described_class.current_oracle_wallet_address).to be_nil
    end
  end
end
