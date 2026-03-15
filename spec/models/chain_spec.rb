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

    it "rejects an invalid rpc_url" do
      chain = build(:chain, rpc_url: "not-a-url")
      expect(chain).not_to be_valid
      expect(chain.errors[:rpc_url]).to include("must be a valid HTTP/HTTPS URL")
    end

    it "rejects an invalid oracle_wallet_address format" do
      chain = build(:chain, oracle_wallet_address: "bad-address")
      expect(chain).not_to be_valid
      expect(chain.errors[:oracle_wallet_address]).to include("must be a valid Starknet address")
    end

    it "allows blank oracle_wallet_address" do
      chain = build(:chain, oracle_wallet_address: nil)
      expect(chain).to be_valid
    end

    it "allows multiple inactive chains" do
      create(:chain, active: false)
      second = build(:chain, :mainnet, active: false)
      expect(second).to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to have_many(:tokens).dependent(:destroy) }
  end

  describe "scope .active" do
    it "returns only active chains" do
      active = create(:chain, :active)
      _inactive = create(:chain, :mainnet, active: false)
      expect(described_class.active).to contain_exactly(active)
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

    it "falls back to credentials when no active chain exists" do
      allow(described_class).to receive(:starknet_cred).and_return(nil)
      allow(described_class).to receive(:starknet_cred).with(:rpc_url_sepolia).and_return("https://cred-rpc.example.com")

      expect(described_class.current_rpc_url).to eq("https://cred-rpc.example.com")
    end

    it "returns nil when no active chain and no credentials" do
      allow(described_class).to receive(:starknet_cred).and_return(nil)

      expect(described_class.current_rpc_url).to be_nil
    end
  end

  describe ".current_oracle_wallet_address" do
    it "returns the oracle_wallet_address of the active chain" do
      oracle_address = "0x0329640ec430a9940ce780b217193708aab515c534ed1bc1442b5a2e9eaa300d"
      chain = create(:chain, :active, oracle_wallet_address: oracle_address)

      expect(described_class.current_oracle_wallet_address).to eq(chain.oracle_wallet_address)
    end

    it "falls back to credentials when no active chain exists" do
      allow(described_class).to receive(:starknet_cred).with(:oracle_wallet_address).and_return("0xcredwallet")
      allow(described_class).to receive(:starknet_cred).with(anything).and_return(nil)
      allow(described_class).to receive(:starknet_cred).with(:oracle_wallet_address).and_return("0xcredwallet")

      expect(described_class.current_oracle_wallet_address).to eq("0xcredwallet")
    end

    it "returns nil when no active chain and no credentials" do
      allow(described_class).to receive(:starknet_cred).and_return(nil)

      expect(described_class.current_oracle_wallet_address).to be_nil
    end
  end

  describe ".current_escrow_contract_address" do
    it "returns the escrow_contract_address of the active chain" do
      address = "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7"
      create(:chain, :active, escrow_contract_address: address)
      expect(described_class.current_escrow_contract_address).to eq(address)
    end

    it "returns nil when no active chain and no credentials" do
      expect(described_class.current_escrow_contract_address).to be_nil
    end
  end

  describe ".current with no chains" do
    it "returns nil when no chains exist" do
      expect(described_class.current).to be_nil
    end
  end
end
