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
        # 1.10 ETH → "1.1 ETH"
        expect(described_class.display(1_100_000_000_000_000_000, symbol: "ETH")).to eq("1.1 ETH")
      end

      it "does not strip trailing zeros when strip_trailing_zeros: false" do
        # 1_000_000_000_000_000_000 wei = 1.0 ETH.
        # BigDecimal("1.0").to_s("F") => "1.0", so the decimal point and zero are preserved.
        # With strip_trailing_zeros: true the output is "1 ETH" (zero and dot removed).
        result = described_class.display(1_000_000_000_000_000_000, symbol: "ETH", strip_trailing_zeros: false)
        expect(result).to eq("1.0 ETH")
      end

      it "does not append a trailing decimal point after stripping" do
        # whole number — should be "1 ETH" not "1. ETH"
        result = described_class.display(1_000_000_000_000_000_000, symbol: "ETH")
        expect(result).not_to include(".")
      end
    end

    context "with a string wei amount (as stored in DB)" do
      it "accepts a string representation of the amount" do
        expect(described_class.display("500000000000000000", symbol: "ETH")).to eq("0.5 ETH")
      end
    end
  end
end
