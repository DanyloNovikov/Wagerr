# frozen_string_literal: true

require "rails_helper"

RSpec.describe Starknet::Constants do
  describe "STARKNET_ADDRESS_RE" do
    subject(:re) { described_class::STARKNET_ADDRESS_RE }

    context "with valid addresses" do
      it "matches a minimal address (0x1)" do
        expect(re).to match("0x1")
      end

      it "matches a full 64-char hex address" do
        expect(re).to match("0x" + "a" * 64)
      end

      it "matches an address with mixed-case hex digits" do
        expect(re).to match("0x" + "aAbBcCdD" * 8)
      end

      it "matches a typical Starknet address with leading zeros" do
        expect(re).to match("0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      end
    end

    context "with invalid addresses" do
      it "rejects an empty string" do
        expect(re).not_to match("")
      end

      it "rejects a string with no 0x prefix" do
        expect(re).not_to match("abcdef1234")
      end

      it "rejects 0x with no hex digits" do
        expect(re).not_to match("0x")
      end

      it "rejects an address that is 65 hex chars (too long)" do
        expect(re).not_to match("0x" + "a" * 65)
      end

      it "rejects addresses with non-hex characters" do
        expect(re).not_to match("0xGGGG")
      end

      it "rejects a plain decimal number" do
        expect(re).not_to match("1234567890")
      end

      it "rejects an address with whitespace" do
        expect(re).not_to match(" 0x1 ")
      end

      it "rejects uppercase 0X prefix" do
        expect(re).not_to match("0X" + "a" * 10)
      end

      it "rejects an address embedded in other text" do
        expect(re).not_to match("addr:0x1end")
      end
    end
  end

  describe "URL_RE" do
    subject(:re) { described_class::URL_RE }

    context "with valid URLs" do
      it "matches a plain http URL" do
        expect(re).to match("http://example.com")
      end

      it "matches a plain https URL" do
        expect(re).to match("https://example.com")
      end

      it "matches an https URL with a path" do
        expect(re).to match("https://example.com/api/v1")
      end

      it "matches a URL with a port" do
        expect(re).to match("https://example.com:8080")
      end

      it "matches a URL with a port and path" do
        expect(re).to match("https://localhost:3000/health")
      end
    end

    context "with invalid URLs" do
      it "rejects an empty string" do
        expect(re).not_to match("")
      end

      it "rejects a URL without a scheme" do
        expect(re).not_to match("example.com")
      end

      it "rejects an ftp URL" do
        expect(re).not_to match("ftp://example.com")
      end

      it "rejects a bare domain with no scheme or slashes" do
        expect(re).not_to match("not a url")
      end

      it "rejects a URL with query params" do
        expect(re).not_to match("https://example.com?key=val")
      end

      it "rejects a URL with a fragment" do
        expect(re).not_to match("https://example.com#section")
      end
    end

    it "matches a URL with an IP address" do
      expect(re).to match("http://192.168.1.1:8080/api")
    end
  end

  describe "FELT_HEX_RE" do
    subject(:re) { described_class::FELT_HEX_RE }

    context "with valid felt hex values" do
      it "matches 0x1" do
        expect(re).to match("0x1")
      end

      it "matches a value with leading zeros after 0x" do
        expect(re).to match("0x00000001")
      end

      it "matches the maximum 63-hex-digit value" do
        expect(re).to match("0x" + "f" * 63)
      end

      it "matches 0x0 (zero — regex matches it; valid_felt? rejects it separately)" do
        expect(re).to match("0x0")
      end

      it "is case-insensitive for hex letters" do
        expect(re).to match("0xABCDEF")
      end
    end

    context "with invalid felt hex values" do
      it "rejects an empty string" do
        expect(re).not_to match("")
      end

      it "rejects a value with 64 non-zero hex digits (too long)" do
        expect(re).not_to match("0x1" + "f" * 63)
      end

      it "rejects a value with no 0x prefix" do
        expect(re).not_to match("abcdef")
      end

      it "rejects a purely decimal string" do
        expect(re).not_to match("12345")
      end

      it "rejects bare 0x with no hex digits" do
        expect(re).not_to match("0x")
      end

      it "matches uppercase 0X prefix (case-insensitive flag)" do
        expect(re).to match("0X1abc")
      end
    end
  end

  describe "FELT_DECIMAL_RE" do
    subject(:re) { described_class::FELT_DECIMAL_RE }

    context "with valid felt decimal values" do
      it "matches a single non-zero digit" do
        expect(re).to match("1")
      end

      it "matches a large decimal number" do
        expect(re).to match("9" * 77)
      end

      it "matches a typical wager amount in wei" do
        expect(re).to match("1000000000000000000")
      end
    end

    context "with invalid felt decimal values" do
      it "rejects zero (single character '0')" do
        expect(re).not_to match("0")
      end

      it "rejects a decimal string that starts with 0 (leading zero)" do
        expect(re).not_to match("01234")
      end

      it "rejects an empty string" do
        expect(re).not_to match("")
      end

      it "rejects a 78-digit decimal (exceeds max 252-bit value range)" do
        expect(re).not_to match("9" * 78)
      end

      it "rejects a hex-prefixed string" do
        expect(re).not_to match("0x1a2b")
      end

      it "rejects a negative number" do
        expect(re).not_to match("-1")
      end

      it "rejects a float" do
        expect(re).not_to match("1.5")
      end

      it "rejects a number with spaces" do
        expect(re).not_to match(" 123 ")
      end
    end
  end

  describe "path constants" do
    it "defines STARKLI_PATH as an absolute path" do
      expect(described_class::STARKLI_PATH).to start_with("/")
    end

    it "defines ACCOUNT_PATH as an absolute path" do
      expect(described_class::ACCOUNT_PATH).to start_with("/")
    end

    it "STARKLI_PATH ends with starkli binary" do
      expect(described_class::STARKLI_PATH).to end_with("/starkli")
    end

    it "ACCOUNT_PATH ends with account.json" do
      expect(described_class::ACCOUNT_PATH).to end_with("/account.json")
    end
  end
end
