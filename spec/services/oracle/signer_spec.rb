# frozen_string_literal: true

require "rails_helper"

RSpec.describe Oracle::Signer do
  let(:payload) do
    {
      match_id: "7",
      winner_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7",
      wager_amount: "100000000000000000",
      commission_rate: "3.5",
      action: "settle",
      timestamp: 1_700_000_000
    }
  end

  describe "#call" do
    subject(:result) { described_class.new(payload: payload).call }

    it "returns a Hash" do
      expect(result).to be_a(Hash)
    end

    it "includes a :signature key" do
      expect(result).to have_key(:signature)
    end

    it "includes a :payload key that equals the original payload" do
      expect(result[:payload]).to eq(payload)
    end

    describe "signature format" do
      it "is a hex string prefixed with 0x" do
        expect(result[:signature]).to match(/\A0x[0-9a-f]{64}\z/)
      end

      it "is exactly 66 characters (0x + 64 hex digits for SHA-256)" do
        expect(result[:signature].length).to eq(66)
      end
    end

    describe "deterministic output" do
      it "produces the same signature for the same payload" do
        first  = described_class.new(payload: payload).call[:signature]
        second = described_class.new(payload: payload).call[:signature]

        expect(first).to eq(second)
      end

      it "produces a different signature when the payload changes" do
        altered_payload = payload.merge(timestamp: payload[:timestamp] + 1)
        original_sig    = described_class.new(payload: payload).call[:signature]
        altered_sig     = described_class.new(payload: altered_payload).call[:signature]

        expect(original_sig).not_to eq(altered_sig)
      end
    end

    describe "correct SHA-256 hash" do
      it "signs the JSON-serialised payload" do
        expected_digest = OpenSSL::Digest::SHA256.hexdigest(payload.to_json)

        expect(result[:signature]).to eq("0x#{expected_digest}")
      end
    end
  end
end
