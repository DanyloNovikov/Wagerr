# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::SignatureVerifier do
  # A valid Starknet felt: non-zero hex string that fits within the field prime.
  # Using a realistic 63-hex-digit value (well under the 252-bit prime).
  let(:valid_felt_r) { "0x06d24e2c7a5e6a3b3ac4d84c9e8f1b2a3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8" }
  let(:valid_felt_s) { "0x01a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8d9e0f1a" }
  let(:address) { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }
  let(:message) { "starkzeal:abcdef1234567890abcd" }

  def verifier(signature:)
    described_class.new(
      starknet_address: address,
      signature: signature,
      expected_message: message
    )
  end

  describe "#call" do
    context "in test environment" do
      # All non-production tests run without the NotImplementedError guard.

      context "with a valid ArgentX signature [r, s]" do
        it "returns true" do
          result = verifier(signature: [ valid_felt_r, valid_felt_s ]).call

          expect(result).to be true
        end
      end

      context "with a valid Braavos signature [sig_type, r, s, ...]" do
        # Braavos prepends a sig_type integer before r and s.
        # sig_type itself may not be a valid felt (e.g. "1"), so the verifier
        # tries both (sig[0], sig[1]) and (sig[1], sig[2]).
        it "returns true when r and s are at positions 1 and 2" do
          sig_type = "1"
          extra    = "0x0000000000000000000000000000000000000000000000000000000000000000"
          result   = verifier(signature: [ sig_type, valid_felt_r, valid_felt_s, extra ]).call

          expect(result).to be true
        end

        it "returns true with a Braavos decimal sig_type and valid hex r/s" do
          sig_type = "123456789"
          result   = verifier(signature: [ sig_type, valid_felt_r, valid_felt_s ]).call

          expect(result).to be true
        end
      end

      context "when the signature is not an array" do
        it "returns false for a string" do
          expect(verifier(signature: "0xdeadbeef").call).to be false
        end

        it "returns false for nil" do
          expect(verifier(signature: nil).call).to be false
        end

        it "returns false for an integer" do
          expect(verifier(signature: 42).call).to be false
        end
      end

      context "when the signature array is too short" do
        it "returns false with only one element" do
          expect(verifier(signature: [ valid_felt_r ]).call).to be false
        end

        it "returns false for an empty array" do
          expect(verifier(signature: []).call).to be false
        end
      end

      context "when both candidate pairs contain zero felts" do
        # "0x0" is explicitly rejected by Starknet::Validations.valid_felt?.
        it "returns false when r is the zero felt (hex)" do
          expect(verifier(signature: [ "0x0", valid_felt_s ]).call).to be false
        end

        it "returns false when s is the zero felt (hex)" do
          expect(verifier(signature: [ valid_felt_r, "0x0" ]).call).to be false
        end

        it "returns false when r is the zero felt (padded hex)" do
          expect(verifier(signature: [ "0x000000000000000000000000000000000000000000000000000000000000000", valid_felt_s ]).call).to be false
        end

        it "returns false when both r and s are zero" do
          expect(verifier(signature: [ "0x0", "0x0" ]).call).to be false
        end
      end

      context "when felts have invalid format" do
        it "returns false when r is a non-prefixed decimal zero" do
          # "0" is rejected: valid_felt? returns false for "0"
          expect(verifier(signature: [ "0", valid_felt_s ]).call).to be false
        end

        it "returns false when r contains non-hex characters" do
          expect(verifier(signature: [ "0xGGGGGG", valid_felt_s ]).call).to be false
        end

        it "returns false when r is an empty string" do
          expect(verifier(signature: [ "", valid_felt_s ]).call).to be false
        end

        it "returns false for a 3-element array where all three are invalid" do
          expect(verifier(signature: [ "0x0", "0x0", "0x0" ]).call).to be false
        end
      end
    end

    context "in production environment" do
      it "raises NotImplementedError regardless of signature validity" do
        allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))

        expect {
          verifier(signature: [ valid_felt_r, valid_felt_s ]).call
        }.to raise_error(NotImplementedError, /not implemented for production/)
      end
    end
  end
end
