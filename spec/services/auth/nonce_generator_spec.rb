# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::NonceGenerator do
  let(:address) { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }

  describe "#call" do
    context "when the address does not yet have a user" do
      it "creates and persists a new user" do
        result = described_class.new(starknet_address: address).call

        expect(result[:user]).to be_persisted
      end

      it "sets the user's starknet_address to the downcased input" do
        result = described_class.new(starknet_address: address).call

        expect(result[:user].starknet_address).to eq(address.downcase)
      end

      it "generates a nonce on the user" do
        result = described_class.new(starknet_address: address).call

        expect(result[:user].nonce).to be_present
      end
    end

    context "when the address already has a user" do
      let!(:existing_user) { create(:user, starknet_address: address) }

      it "returns the existing user without creating a duplicate" do
        expect {
          described_class.new(starknet_address: address).call
        }.not_to change(User, :count)
      end

      it "returns the same user record" do
        result = described_class.new(starknet_address: address).call

        expect(result[:user].id).to eq(existing_user.id)
      end

      it "regenerates the nonce on the existing user" do
        old_nonce = existing_user.nonce
        result    = described_class.new(starknet_address: address).call

        expect(result[:user].nonce).not_to eq(old_nonce)
      end
    end

    describe "nonce format" do
      it "sets a 64-character hex nonce (32 bytes)" do
        result = described_class.new(starknet_address: address).call

        expect(result[:user].nonce).to match(/\A[0-9a-f]{64}\z/)
      end

      it "generates a unique nonce on each invocation" do
        first  = described_class.new(starknet_address: address).call[:user].nonce

        address2 = "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc8"
        second = described_class.new(starknet_address: address2).call[:user].nonce

        expect(first).not_to eq(second)
      end
    end

    describe "nonce_message construction" do
      it "starts with the starkzeal: prefix" do
        result = described_class.new(starknet_address: address).call

        expect(result[:nonce_message]).to start_with("starkzeal:")
      end

      it "is at most 31 characters long (felt252 constraint)" do
        result = described_class.new(starknet_address: address).call

        expect(result[:nonce_message].length).to be <= 31
      end

      it "matches user#nonce_message" do
        result = described_class.new(starknet_address: address).call

        expect(result[:nonce_message]).to eq(result[:user].nonce_message)
      end

      it "incorporates the first 20 characters of the nonce" do
        result    = described_class.new(starknet_address: address).call
        short     = result[:user].nonce[0, 20]
        expected  = "starkzeal:#{short}"

        expect(result[:nonce_message]).to eq(expected)
      end
    end

    describe "address normalisation" do
      it "downcases a mixed-case address before lookup" do
        mixed = "0x049D36570D4E46F48E99674BD3FCC84644DDD6B96F7C741B1562B82F9E004DC7"
        result = described_class.new(starknet_address: mixed).call

        expect(result[:user].starknet_address).to eq(mixed.downcase)
      end
    end

    describe "return value structure" do
      it "returns a hash with :user and :nonce_message keys" do
        result = described_class.new(starknet_address: address).call
        expect(result.keys).to contain_exactly(:user, :nonce_message)
      end
    end

    describe "invalid address" do
      it "raises validation error for blank address" do
        expect {
          described_class.new(starknet_address: "").call
        }.to raise_error(ActiveRecord::RecordInvalid)
      end

      it "raises validation error for nil address" do
        expect {
          described_class.new(starknet_address: nil).call
        }.to raise_error(ActiveRecord::RecordInvalid)
      end

      it "raises validation error for invalid format" do
        expect {
          described_class.new(starknet_address: "not-an-address").call
        }.to raise_error(ActiveRecord::RecordInvalid)
      end
    end
  end
end
