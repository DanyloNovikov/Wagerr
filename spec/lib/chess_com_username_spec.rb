# frozen_string_literal: true

require "rails_helper"

RSpec.describe ChessComUsername do
  describe ".normalize" do
    it "downcases an uppercase username" do
      expect(described_class.normalize("MAGNUS")).to eq("magnus")
    end

    it "strips leading whitespace" do
      expect(described_class.normalize("  hikaru")).to eq("hikaru")
    end

    it "strips trailing whitespace" do
      expect(described_class.normalize("hikaru  ")).to eq("hikaru")
    end

    it "strips both leading and trailing whitespace simultaneously" do
      expect(described_class.normalize("  Magnus  ")).to eq("magnus")
    end

    it "downcases mixed-case usernames" do
      expect(described_class.normalize("CamelCase")).to eq("camelcase")
    end

    it "returns an empty string for a nil argument (via to_s)" do
      expect(described_class.normalize(nil)).to eq("")
    end

    it "returns an empty string for an empty string input" do
      expect(described_class.normalize("")).to eq("")
    end

    it "preserves underscores and hyphens that are already downcased" do
      expect(described_class.normalize("chess_player-1")).to eq("chess_player-1")
    end

    it "handles a username that is already normalized without modification" do
      expect(described_class.normalize("magnus")).to eq("magnus")
    end
  end
end
