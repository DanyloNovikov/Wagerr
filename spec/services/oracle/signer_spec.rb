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

    it "returns exactly :signature and :payload keys" do
      expect(result.keys).to contain_exactly(:signature, :payload)
    end

    it "does not mutate the original payload" do
      original = payload.dup
      described_class.new(payload: payload).call
      expect(payload).to eq(original)
    end

    context "with an empty payload" do
      let(:payload) { {} }

      it "produces a valid signature" do
        expect(result[:signature]).to match(/\A0x[0-9a-f]{64}\z/)
      end
    end

    context "with nil values in payload" do
      let(:payload) { { match_id: nil, winner_address: nil } }

      it "produces a valid signature" do
        expect(result[:signature]).to match(/\A0x[0-9a-f]{64}\z/)
      end
    end

    context "with different match_id" do
      it "produces a different signature" do
        sig1 = described_class.new(payload: payload).call[:signature]
        sig2 = described_class.new(payload: payload.merge(match_id: "999")).call[:signature]
        expect(sig1).not_to eq(sig2)
      end
    end
  end
end
