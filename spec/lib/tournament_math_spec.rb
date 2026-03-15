# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentMath do
  describe ".next_power_of_2" do
    it "returns 1 for 0" do
      expect(described_class.next_power_of_2(0)).to eq(1)
    end

    it "returns 1 for 1 (1 is itself a power of 2)" do
      expect(described_class.next_power_of_2(1)).to eq(1)
    end

    it "returns 2 for 2 (exact power of 2)" do
      expect(described_class.next_power_of_2(2)).to eq(2)
    end

    it "returns 4 for 3 (next power of 2 above 3)" do
      expect(described_class.next_power_of_2(3)).to eq(4)
    end

    it "returns 4 for 4 (exact power of 2)" do
      expect(described_class.next_power_of_2(4)).to eq(4)
    end

    it "returns 8 for 5" do
      expect(described_class.next_power_of_2(5)).to eq(8)
    end

    it "returns 8 for 6" do
      expect(described_class.next_power_of_2(6)).to eq(8)
    end

    it "returns 8 for 7" do
      expect(described_class.next_power_of_2(7)).to eq(8)
    end

    it "returns 8 for 8 (exact power of 2)" do
      expect(described_class.next_power_of_2(8)).to eq(8)
    end

    it "returns 16 for 16 (exact power of 2)" do
      expect(described_class.next_power_of_2(16)).to eq(16)
    end

    it "returns 32 for 17" do
      expect(described_class.next_power_of_2(17)).to eq(32)
    end

    it "returns 32 for 32 (exact power of 2 — typical max tournament size)" do
      expect(described_class.next_power_of_2(32)).to eq(32)
    end

    it "returns 64 for 33" do
      expect(described_class.next_power_of_2(33)).to eq(64)
    end

    it "returns 1 for negative input" do
      expect(described_class.next_power_of_2(-5)).to eq(1)
    end

    it "returns 16 for 15 (just below power of 2)" do
      expect(described_class.next_power_of_2(15)).to eq(16)
    end

    it "returns 32 for 31 (just below power of 2)" do
      expect(described_class.next_power_of_2(31)).to eq(32)
    end

    it "returns 64 for 63 (just below power of 2)" do
      expect(described_class.next_power_of_2(63)).to eq(64)
    end

    it "returns 128 for 128 (exact power of 2)" do
      expect(described_class.next_power_of_2(128)).to eq(128)
    end

    it "returns 256 for 129" do
      expect(described_class.next_power_of_2(129)).to eq(256)
    end

    it "returns 1024 for 1024 (exact power of 2)" do
      expect(described_class.next_power_of_2(1024)).to eq(1024)
    end
  end
end
