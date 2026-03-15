# frozen_string_literal: true

require "rails_helper"

RSpec.describe TokenAmountFormatter do
  describe ".display" do
    context "with standard 18-decimal tokens (ETH default)" do
      it "formats exactly 1 ETH as '1 ETH'" do
        expect(described_class.display(1_000_000_000_000_000_000, symbol: "ETH")).to eq("1 ETH")
      end

      it "formats 1.5 ETH stripping no meaningful zeros" do
        expect(described_class.display(1_500_000_000_000_000_000, symbol: "ETH")).to eq("1.5 ETH")
      end

      it "formats 1.1 ETH correctly" do
        expect(described_class.display(1_100_000_000_000_000_000, symbol: "ETH")).to eq("1.1 ETH")
      end

      it "formats 1.2 ETH correctly" do
        expect(described_class.display(1_200_000_000_000_000_000, symbol: "ETH")).to eq("1.2 ETH")
      end

      it "uses the supplied symbol in the output" do
        expect(described_class.display(1_000_000_000_000_000_000, symbol: "STRK")).to eq("1 STRK")
      end

      it "uses the default 18 decimals when decimals: is omitted" do
        expect(described_class.display(2_000_000_000_000_000_000, symbol: "TOKEN")).to eq("2 TOKEN")
      end
    end

    context "with 6-decimal tokens (USDC)" do
      it "formats exactly 1 USDC" do
        expect(described_class.display(1_000_000, decimals: 6, symbol: "USDC")).to eq("1 USDC")
      end

      it "formats 1.5 USDC" do
        expect(described_class.display(1_500_000, decimals: 6, symbol: "USDC")).to eq("1.5 USDC")
      end
    end

    context "with zero amount" do
      it "formats a zero amount as '0 TOKEN'" do
        expect(described_class.display(0, symbol: "ETH")).to eq("0 ETH")
      end

      it "formats a zero string amount as '0 TOKEN'" do
        expect(described_class.display("0", symbol: "ETH")).to eq("0 ETH")
      end
    end

    context "with trailing zero stripping" do
      it "strips trailing zeros from the decimal part by default" do
        expect(described_class.display(1_100_000_000_000_000_000, symbol: "ETH")).to eq("1.1 ETH")
      end

      it "does not strip trailing zeros when strip_trailing_zeros: false" do
        result = described_class.display(1_000_000_000_000_000_000, symbol: "ETH", strip_trailing_zeros: false)
        expect(result).to eq("1.0 ETH")
      end

      it "does not append a trailing decimal point after stripping" do
        result = described_class.display(1_000_000_000_000_000_000, symbol: "ETH")
        expect(result).not_to include(".")
      end
    end

    context "with a string wei amount (as stored in DB)" do
      it "accepts a string representation of the amount" do
        expect(described_class.display("500000000000000000", symbol: "ETH")).to eq("0.5 ETH")
      end
    end

    context "with very small amounts" do
      it "formats 1 wei as full decimal" do
        expect(described_class.display(1, symbol: "ETH")).to eq("0.000000000000000001 ETH")
      end

      it "formats 10 wei correctly" do
        expect(described_class.display(10, symbol: "ETH")).to eq("0.00000000000000001 ETH")
      end
    end

    context "with very large amounts" do
      it "formats 1000 ETH" do
        expect(described_class.display("1000000000000000000000", symbol: "ETH")).to eq("1000 ETH")
      end

      it "preserves precision for large wei values that lose precision in Float" do
        wei = "9999999999999999999"
        result = described_class.display(wei, symbol: "ETH")
        expect(result).to eq("9.999999999999999999 ETH")
      end
    end

    context "with nil input" do
      it "treats nil as zero" do
        expect(described_class.display(nil, symbol: "ETH")).to eq("0 ETH")
      end
    end

    context "with decimals: 0" do
      it "returns the raw integer amount" do
        expect(described_class.display(42, decimals: 0, symbol: "WEI")).to eq("42 WEI")
      end
    end

    context "with default symbol" do
      it "uses TOKEN when symbol is not specified" do
        expect(described_class.display(1_000_000_000_000_000_000)).to eq("1 TOKEN")
      end
    end

    context "strip_trailing_zeros: false with fractional amount" do
      it "preserves trailing zeros in the decimal part" do
        result = described_class.display(1_100_000_000_000_000_000, symbol: "ETH", strip_trailing_zeros: false)
        expect(result).to eq("1.1 ETH")
      end

      it "preserves .0 for whole number" do
        result = described_class.display(2_000_000_000_000_000_000, symbol: "ETH", strip_trailing_zeros: false)
        expect(result).to eq("2.0 ETH")
      end
    end
  end
end
