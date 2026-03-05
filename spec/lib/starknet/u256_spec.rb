# frozen_string_literal: true

require "rails_helper"

RSpec.describe Starknet::U256 do
  # ---------------------------------------------------------------------------
  # .parse
  # ---------------------------------------------------------------------------

  describe ".parse" do
    it "raises ArgumentError for an empty felts array" do
      expect { described_class.parse([]) }.to raise_error(ArgumentError, /non-empty array/)
    end

    it "raises ArgumentError when felts is nil" do
      expect { described_class.parse(nil) }.to raise_error(ArgumentError, /non-empty array/)
    end

    it "raises ArgumentError when the low felt is not a 0x-prefixed hex string" do
      expect { described_class.parse([ "123" ]) }.to raise_error(ArgumentError, /hex string/)
    end

    it "raises ArgumentError when the high felt is not a 0x-prefixed hex string" do
      expect { described_class.parse([ "0x1", "99" ]) }.to raise_error(ArgumentError, /hex string/)
    end

    it "parses a single felt with no high component" do
      expect(described_class.parse([ "0x1" ])).to eq(1)
    end

    it "parses a larger single felt" do
      expect(described_class.parse([ "0x5" ])).to eq(5)
    end

    it "parses a felt with an explicit zero high component" do
      expect(described_class.parse([ "0xa", "0x0" ])).to eq(10)
    end

    it "uses 2^128 multiplication for the high component" do
      # low=0, high=1  →  0 + (1 << 128)
      expect(described_class.parse([ "0x0", "0x1" ])).to eq(2**128)
    end

    it "combines low and high components correctly" do
      # low=1, high=1  →  1 + (1 << 128)
      expect(described_class.parse([ "0x1", "0x1" ])).to eq(2**128 + 1)
    end

    it "parses a realistic ETH wager amount in wei (fits in low, high stays 0)" do
      # 1 ETH = 10^18 wei, well within 128-bit low component
      wei = 1_000_000_000_000_000_000
      hex_wei = "0x#{wei.to_s(16)}"
      expect(described_class.parse([ hex_wei ])).to eq(wei)
    end
  end

  # ---------------------------------------------------------------------------
  # .from_integer
  # ---------------------------------------------------------------------------

  describe ".from_integer" do
    it "encodes 0 as low=0x0, high=0x0" do
      expect(described_class.from_integer(0)).to eq({ low: "0x0", high: "0x0" })
    end

    it "encodes a small integer entirely in low with high=0x0" do
      expect(described_class.from_integer(1)).to eq({ low: "0x1", high: "0x0" })
    end

    it "encodes 2^128 as low=0x0, high=0x1" do
      expect(described_class.from_integer(2**128)).to eq({ low: "0x0", high: "0x1" })
    end

    it "encodes a value that spans both low and high components" do
      expect(described_class.from_integer(2**128 + 5)).to eq({ low: "0x5", high: "0x1" })
    end

    it "encodes a realistic 1 ETH wager in wei with low component and zero high" do
      wei = 1_000_000_000_000_000_000
      result = described_class.from_integer(wei)
      expect(result[:low]).to eq("0x#{wei.to_s(16)}")
      expect(result[:high]).to eq("0x0")
    end

    it "raises ArgumentError for a negative value" do
      expect { described_class.from_integer(-1) }.to raise_error(ArgumentError, /non-negative/)
    end

    it "round-trips with parse for small values" do
      value = 42
      tuple = described_class.from_integer(value)
      expect(described_class.parse([ tuple[:low], tuple[:high] ])).to eq(value)
    end

    it "round-trips with parse for values larger than 2^128" do
      value = 2**128 + 999
      tuple = described_class.from_integer(value)
      expect(described_class.parse([ tuple[:low], tuple[:high] ])).to eq(value)
    end
  end
end
