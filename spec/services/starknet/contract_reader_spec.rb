# frozen_string_literal: true

require "rails_helper"

RSpec.describe Starknet::ContractReader do
  let(:token_address)  { "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d" }
  let(:wallet_address) { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }
  let(:escrow_address) { "0x06b3c0ddd94263c33a9387e1fde62fe1dae01d962404e2d9c16ddf1fbbed8ed1" }
  let(:oracle_address) { "0x0329640ec430a9940ce780b217193708aab515c534ed1bc1442b5a2e9eaa300d" }
  let(:rpc_url)        { "https://starknet-sepolia.example.com/rpc" }

  before do
    allow(Chain).to receive(:current_rpc_url).and_return(rpc_url)
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(Starknet::Constants::STARKLI_PATH).and_return(true)
  end

  describe "initialization" do
    context "when RPC URL is not configured" do
      before { allow(Chain).to receive(:current_rpc_url).and_return(nil) }

      it "raises ReadError" do
        expect { described_class.new }.to raise_error(Starknet::ContractReader::ReadError, /No RPC URL/)
      end
    end

    context "when starkli binary is not found" do
      before { allow(File).to receive(:exist?).with(Starknet::Constants::STARKLI_PATH).and_return(false) }

      it "raises ReadError" do
        expect { described_class.new }.to raise_error(Starknet::ContractReader::ReadError, /starkli not found/)
      end
    end

    context "when RPC URL has an invalid format" do
      before { allow(Chain).to receive(:current_rpc_url).and_return("not-a-url") }

      it "raises ReadError" do
        expect { described_class.new }.to raise_error(Starknet::ContractReader::ReadError, /Invalid URL/)
      end
    end
  end

  describe "#token_balance_of" do
    let(:reader) { described_class.new }

    context "when starkli returns a u256 low/high pair" do
      let(:low_felt)  { "0x0de0b6b3a7640000" } # 10^18 in hex
      let(:high_felt) { "0x0" }
      let(:stdout)    { "[#{low_felt}, #{high_felt}]\n" }
      let(:status)    { instance_double(Process::Status, success?: true) }

      before do
        allow(Open3).to receive(:capture3).and_return([ stdout, "", status ])
      end

      it "returns the parsed u256 integer" do
        result = reader.token_balance_of(token_address, wallet_address)

        expect(result).to eq(10**18)
      end
    end

    context "when starkli returns only a low felt (value fits in 128 bits)" do
      let(:stdout) { "0x00000000000000000000000000000064\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before do
        allow(Open3).to receive(:capture3).and_return([ stdout, "", status ])
      end

      it "parses the single felt as the balance" do
        result = reader.token_balance_of(token_address, wallet_address)

        expect(result).to eq(100)
      end
    end

    context "with an invalid token_address" do
      it "raises ReadError before calling starkli" do
        expect(Open3).not_to receive(:capture3)
        expect {
          reader.token_balance_of("not-an-address", wallet_address)
        }.to raise_error(Starknet::ContractReader::ReadError, /Invalid Starknet address for token_address/)
      end
    end

    context "with an invalid wallet_address" do
      it "raises ReadError before calling starkli" do
        expect(Open3).not_to receive(:capture3)
        expect {
          reader.token_balance_of(token_address, "bad")
        }.to raise_error(Starknet::ContractReader::ReadError, /Invalid Starknet address for wallet_address/)
      end
    end

    context "when starkli exits with a non-zero status" do
      let(:status) { instance_double(Process::Status, success?: false) }

      before do
        allow(Open3).to receive(:capture3).and_return([ "", "ContractNotFound", status ])
      end

      it "raises ReadError with the starkli stderr output" do
        expect {
          reader.token_balance_of(token_address, wallet_address)
        }.to raise_error(Starknet::ContractReader::ReadError, /starkli call failed/)
      end
    end
  end

  describe "#escrow_balance" do
    let(:reader) { described_class.new }

    context "when an escrow contract address is configured" do
      let(:stdout) { "0x0000000000000000000000000000007b\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before do
        allow(Chain).to receive(:current_escrow_contract_address).and_return(escrow_address)
        allow(Open3).to receive(:capture3).and_return([ stdout, "", status ])
      end

      it "returns the escrow balance as an integer" do
        result = reader.escrow_balance(token_address)

        expect(result).to eq(123)
      end

      it "calls starkli with the escrow contract address as the wallet argument" do
        expect(Open3).to receive(:capture3) do |*args|
          expect(args).to include(escrow_address)
          [ stdout, "", status ]
        end

        reader.escrow_balance(token_address)
      end
    end

    context "when no escrow contract address is configured" do
      before { allow(Chain).to receive(:current_escrow_contract_address).and_return(nil) }

      it "raises ReadError" do
        expect {
          reader.escrow_balance(token_address)
        }.to raise_error(Starknet::ContractReader::ReadError, /No escrow contract address/)
      end
    end
  end

  describe "#oracle_wallet_balance" do
    let(:reader) { described_class.new }

    context "when an oracle wallet address is configured" do
      let(:stdout) { "0x0000000000000000000000000000000a\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before do
        allow(Chain).to receive(:current_oracle_wallet_address).and_return(oracle_address)
        allow(Open3).to receive(:capture3).and_return([ stdout, "", status ])
      end

      it "returns the oracle wallet balance as an integer" do
        result = reader.oracle_wallet_balance(token_address)

        expect(result).to eq(10)
      end
    end

    context "when no oracle wallet address is configured" do
      before { allow(Chain).to receive(:current_oracle_wallet_address).and_return(nil) }

      it "raises ReadError" do
        expect {
          reader.oracle_wallet_balance(token_address)
        }.to raise_error(Starknet::ContractReader::ReadError, /No oracle wallet address/)
      end
    end
  end

  describe "ReadError" do
    it "is a subclass of StandardError" do
      expect(described_class::ReadError.ancestors).to include(StandardError)
    end
  end

  describe "starkli command format" do
    let(:reader) { described_class.new }
    let(:status) { instance_double(Process::Status, success?: true) }

    before do
      allow(Open3).to receive(:capture3).and_return(["0x64\n", "", status])
    end

    it "passes --rpc and --block latest to starkli" do
      expect(Open3).to receive(:capture3) do |*args|
        expect(args).to include("--rpc", rpc_url, "--block", "latest")
        ["0x64\n", "", status]
      end

      reader.token_balance_of(token_address, wallet_address)
    end

    it "passes balance_of as the function name" do
      expect(Open3).to receive(:capture3) do |*args|
        expect(args).to include("balance_of")
        ["0x64\n", "", status]
      end

      reader.token_balance_of(token_address, wallet_address)
    end
  end

  describe "logging on starkli failure" do
    let(:reader) { described_class.new }
    let(:status) { instance_double(Process::Status, success?: false) }

    before do
      allow(Open3).to receive(:capture3).and_return(["", "ContractNotFound", status])
    end

    it "logs the error via Rails.logger.error" do
      expect(Rails.logger).to receive(:error).with(/starkli call failed/)
      reader.token_balance_of(token_address, wallet_address) rescue nil
    end
  end

  describe "zero balance" do
    let(:reader) { described_class.new }
    let(:status) { instance_double(Process::Status, success?: true) }

    before do
      allow(Open3).to receive(:capture3).and_return(["0x0\n", "", status])
    end

    it "returns 0" do
      expect(reader.token_balance_of(token_address, wallet_address)).to eq(0)
    end
  end
end
