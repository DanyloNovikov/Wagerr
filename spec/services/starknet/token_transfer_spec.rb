# frozen_string_literal: true

require "rails_helper"

RSpec.describe Starknet::TokenTransfer do
  let(:token_address)  { "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d" }
  let(:recipient)      { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }
  let(:amount_wei)     { 1_000_000_000_000_000_000 } # 1 STRK in wei
  let(:rpc_url)        { "https://starknet-sepolia.example.com/rpc" }

  before do
    allow(Chain).to receive(:current_rpc_url).and_return(rpc_url)
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with(Starknet::Constants::STARKLI_PATH).and_return(true)
    allow(File).to receive(:exist?).with(Starknet::Constants::ACCOUNT_PATH).and_return(true)
  end

  describe "initialization" do
    context "when RPC URL is not configured" do
      before { allow(Chain).to receive(:current_rpc_url).and_return(nil) }

      it "raises TransferError" do
        expect { described_class.new }.to raise_error(Starknet::TokenTransfer::TransferError, /No RPC URL/)
      end
    end

    context "when starkli binary is not found" do
      before { allow(File).to receive(:exist?).with(Starknet::Constants::STARKLI_PATH).and_return(false) }

      it "raises TransferError" do
        expect { described_class.new }.to raise_error(Starknet::TokenTransfer::TransferError, /starkli not found/)
      end
    end

    context "when the account file is not found" do
      before { allow(File).to receive(:exist?).with(Starknet::Constants::ACCOUNT_PATH).and_return(false) }

      it "raises TransferError" do
        expect { described_class.new }.to raise_error(Starknet::TokenTransfer::TransferError, /Account file not found/)
      end
    end

    context "when RPC URL has an invalid format" do
      before { allow(Chain).to receive(:current_rpc_url).and_return("ftp://invalid") }

      it "raises TransferError" do
        expect { described_class.new }.to raise_error(Starknet::TokenTransfer::TransferError, /Invalid URL/)
      end
    end
  end

  describe "#transfer" do
    let(:transferer) { described_class.new }

    context "when starkli succeeds" do
      let(:tx_hash) { "0xdeadbeefcafe1234abcdef0000000000000000000000000000000000000001" }
      let(:stdout)  { "Transaction accepted: #{tx_hash}\n" }
      let(:status)  { instance_double(Process::Status, success?: true) }

      before do
        allow(Open3).to receive(:capture3).and_return([ stdout, "", status ])
      end

      it "returns the transaction hash" do
        result = transferer.transfer(
          token_address: token_address,
          recipient: recipient,
          amount_wei: amount_wei
        )

        expect(result).to eq(tx_hash)
      end

      it "calls starkli invoke with the token address" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include(token_address)
          [ stdout, "", status ]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end

      it "calls starkli invoke with the recipient address" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include(recipient)
          [ stdout, "", status ]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end

      it "passes u256 low/high felts derived from amount_wei" do
        u256 = Starknet::U256.from_integer(amount_wei)

        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include(u256[:low])
          expect(args).to include(u256[:high])
          [ stdout, "", status ]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end

      it "passes the account file path to starkli" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include(Starknet::Constants::ACCOUNT_PATH)
          [ stdout, "", status ]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end

      it "passes the RPC URL to starkli" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include(rpc_url)
          [ stdout, "", status ]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end
    end

    context "when starknet output contains no hex transaction hash" do
      let(:stdout) { "Done.\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before { allow(Open3).to receive(:capture3).and_return([ stdout, "", status ]) }

      it "returns nil" do
        result = transferer.transfer(
          token_address: token_address,
          recipient: recipient,
          amount_wei: amount_wei
        )

        expect(result).to be_nil
      end
    end

    context "with an invalid token_address" do
      it "raises TransferError before calling starkli" do
        expect(Open3).not_to receive(:capture3)
        expect {
          transferer.transfer(token_address: "bad", recipient: recipient, amount_wei: amount_wei)
        }.to raise_error(Starknet::TokenTransfer::TransferError, /Invalid Starknet address for token_address/)
      end
    end

    context "with an invalid recipient address" do
      it "raises TransferError before calling starkli" do
        expect(Open3).not_to receive(:capture3)
        expect {
          transferer.transfer(token_address: token_address, recipient: "bad", amount_wei: amount_wei)
        }.to raise_error(Starknet::TokenTransfer::TransferError, /Invalid Starknet address for recipient/)
      end
    end

    context "when starkli exits with a non-zero status" do
      let(:status) { instance_double(Process::Status, success?: false) }

      before do
        allow(Open3).to receive(:capture3).and_return([ "", "Error: insufficient funds", status ])
      end

      it "raises TransferError with the stderr content" do
        expect {
          transferer.transfer(
            token_address: token_address,
            recipient: recipient,
            amount_wei: amount_wei
          )
        }.to raise_error(Starknet::TokenTransfer::TransferError, /Transfer failed/)
      end

      it "logs the error" do
        expect(Rails.logger).to receive(:error).with(/Transfer failed/)
        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei) rescue nil
      end
    end

    context "logging on success" do
      let(:tx_hash) { "0xabc123" }
      let(:stdout)  { "Transaction accepted: #{tx_hash}\n" }
      let(:status)  { instance_double(Process::Status, success?: true) }

      before { allow(Open3).to receive(:capture3).and_return([stdout, "", status]) }

      it "logs the transfer initiation" do
        expect(Rails.logger).to receive(:info).with(/Transferring.*wei/)
        expect(Rails.logger).to receive(:info).with(/Transaction submitted/)
        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end
    end

    context "starkli command details" do
      let(:stdout) { "0xabc\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before { allow(Open3).to receive(:capture3).and_return([stdout, "", status]) }

      it "passes --watch flag" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include("--watch")
          [stdout, "", status]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end

      it "passes STARKNET_KEYSTORE_PASSWORD as env variable" do
        expect(Open3).to receive(:capture3) do |env, *_args|
          expect(env).to have_key("STARKNET_KEYSTORE_PASSWORD")
          [stdout, "", status]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: amount_wei)
      end
    end

    context "with zero amount" do
      let(:stdout) { "0xabc\n" }
      let(:status) { instance_double(Process::Status, success?: true) }

      before { allow(Open3).to receive(:capture3).and_return([stdout, "", status]) }

      it "passes u256 zero (low=0x0, high=0x0)" do
        expect(Open3).to receive(:capture3) do |_env, *args|
          expect(args).to include("0x0", "0x0")
          [stdout, "", status]
        end

        transferer.transfer(token_address: token_address, recipient: recipient, amount_wei: 0)
      end
    end
  end

  describe "TransferError" do
    it "is a subclass of StandardError" do
      expect(described_class::TransferError.ancestors).to include(StandardError)
    end
  end
end
