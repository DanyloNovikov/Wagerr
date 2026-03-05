# frozen_string_literal: true

require "rails_helper"

RSpec.describe Starknet::Validations do
  # ---------------------------------------------------------------------------
  # valid_address?
  # ---------------------------------------------------------------------------

  describe ".valid_address?" do
    it "returns true for a well-formed Starknet address" do
      expect(described_class.valid_address?("0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")).to be true
    end

    it "returns true for a minimal address (0x1)" do
      expect(described_class.valid_address?("0x1")).to be true
    end

    it "returns false for an empty string" do
      expect(described_class.valid_address?("")).to be false
    end

    it "returns false for an address missing the 0x prefix" do
      expect(described_class.valid_address?("abcdef1234")).to be false
    end

    it "returns false for an address that is too long (65 hex digits)" do
      expect(described_class.valid_address?("0x" + "a" * 65)).to be false
    end

    it "calls to_s on the argument, so nil does not raise" do
      expect(described_class.valid_address?(nil)).to be false
    end
  end

  # ---------------------------------------------------------------------------
  # validate_address!
  # ---------------------------------------------------------------------------

  describe ".validate_address!" do
    it "returns nil (does not raise) for a valid address" do
      expect(described_class.validate_address!("0x1", "wallet")).to be_nil
    end

    it "raises StandardError by default for an invalid address" do
      expect { described_class.validate_address!("not-an-address", "wallet") }
        .to raise_error(StandardError, /Invalid Starknet address for wallet/)
    end

    it "includes the field name and the bad value in the error message" do
      expect { described_class.validate_address!("bad", "creator_wallet") }
        .to raise_error(StandardError, /creator_wallet.*bad/)
    end

    it "raises the supplied error_class instead of StandardError" do
      expect { described_class.validate_address!("bad", "wallet", error_class: ArgumentError) }
        .to raise_error(ArgumentError)
    end

    it "does not raise when error_class is a custom error and address is valid" do
      expect { described_class.validate_address!("0xabc", "wallet", error_class: ArgumentError) }
        .not_to raise_error
    end
  end

  # ---------------------------------------------------------------------------
  # valid_url?
  # ---------------------------------------------------------------------------

  describe ".valid_url?" do
    it "returns true for a valid https URL" do
      expect(described_class.valid_url?("https://api.chess.com")).to be true
    end

    it "returns true for a valid http URL with a path" do
      expect(described_class.valid_url?("http://localhost:3000/health")).to be true
    end

    it "returns false for a URL without a scheme" do
      expect(described_class.valid_url?("example.com")).to be false
    end

    it "returns false for an empty string" do
      expect(described_class.valid_url?("")).to be false
    end

    it "returns false for a non-http scheme" do
      expect(described_class.valid_url?("ftp://files.example.com")).to be false
    end

    it "calls to_s on the argument, so nil does not raise" do
      expect(described_class.valid_url?(nil)).to be false
    end
  end

  # ---------------------------------------------------------------------------
  # validate_url!
  # ---------------------------------------------------------------------------

  describe ".validate_url!" do
    it "returns nil (does not raise) for a valid URL" do
      expect(described_class.validate_url!("https://api.chess.com", "provider_url")).to be_nil
    end

    it "raises StandardError by default for an invalid URL" do
      expect { described_class.validate_url!("not-a-url", "provider_url") }
        .to raise_error(StandardError, /Invalid URL for provider_url/)
    end

    it "includes the field name and the bad value in the error message" do
      expect { described_class.validate_url!("bad", "api_endpoint") }
        .to raise_error(StandardError, /api_endpoint.*bad/)
    end

    it "raises the supplied error_class instead of StandardError" do
      expect { described_class.validate_url!("bad", "url", error_class: TypeError) }
        .to raise_error(TypeError)
    end
  end

  # ---------------------------------------------------------------------------
  # valid_felt?
  # ---------------------------------------------------------------------------

  describe ".valid_felt?" do
    context "with valid felt values" do
      it "returns true for a positive decimal string" do
        expect(described_class.valid_felt?("1")).to be true
      end

      it "returns true for a large decimal wager amount" do
        expect(described_class.valid_felt?("100000000000000000")).to be true
      end

      it "returns true for a non-zero hex felt" do
        expect(described_class.valid_felt?("0x1a2b3c")).to be true
      end

      it "returns true for a hex felt with leading zeros after 0x" do
        expect(described_class.valid_felt?("0x0000001")).to be true
      end
    end

    context "with zero values (all rejected)" do
      it "returns false for the decimal zero '0'" do
        expect(described_class.valid_felt?("0")).to be false
      end

      it "returns false for '0x0'" do
        expect(described_class.valid_felt?("0x0")).to be false
      end

      it "returns false for '0x0000' (all-zero hex string)" do
        expect(described_class.valid_felt?("0x0000")).to be false
      end
    end

    context "with non-string or blank inputs" do
      it "returns false for nil" do
        expect(described_class.valid_felt?(nil)).to be false
      end

      it "returns false for an empty string" do
        expect(described_class.valid_felt?("")).to be false
      end

      it "returns false for an integer (not a String)" do
        expect(described_class.valid_felt?(1)).to be false
      end
    end

    context "with out-of-range or malformed values" do
      it "returns false for a 78-digit decimal (exceeds 252-bit felt range)" do
        expect(described_class.valid_felt?("9" * 78)).to be false
      end

      it "returns false for a hex felt with 64 non-zero digits (too long)" do
        expect(described_class.valid_felt?("0x1" + "f" * 63)).to be false
      end

      it "returns false for a random non-numeric string" do
        expect(described_class.valid_felt?("not-a-felt")).to be false
      end
    end
  end
end
