# frozen_string_literal: true

require "rails_helper"

RSpec.describe GameStatSerializer do
  def build_stat(wins:, losses:, draws:, total:, game_name: "Chess.com", game_slug: "chess-com")
    double(
      "GameStat",
      game_name: game_name,
      game_slug: game_slug,
      wins: wins,
      losses: losses,
      draws: draws,
      total: total
    )
  end

  describe "#as_json" do
    context "with a normal stat record" do
      subject(:result) { described_class.new(stat).as_json }

      let(:stat) { build_stat(wins: 8, losses: 3, draws: 1, total: 12) }


      it "includes all expected keys" do
        expect(result.keys).to contain_exactly(
          :game_name, :game_slug, :wins, :losses, :draws, :total, :win_rate
        )
      end

      it "serializes game_name" do
        expect(result[:game_name]).to eq("Chess.com")
      end

      it "serializes game_slug" do
        expect(result[:game_slug]).to eq("chess-com")
      end

      it "serializes wins" do
        expect(result[:wins]).to eq(8)
      end

      it "serializes losses" do
        expect(result[:losses]).to eq(3)
      end

      it "serializes draws" do
        expect(result[:draws]).to eq(1)
      end

      it "serializes total" do
        expect(result[:total]).to eq(12)
      end

      it "calculates win_rate as a percentage rounded to 1 decimal" do
        expect(result[:win_rate]).to eq(66.7)
      end
    end

    context "with a perfect record" do
      let(:stat) { build_stat(wins: 5, losses: 0, draws: 0, total: 5) }

      it "calculates win_rate as 100.0" do
        expect(described_class.new(stat).as_json[:win_rate]).to eq(100.0)
      end
    end

    context "with zero total (no games played)" do
      let(:stat) { build_stat(wins: 0, losses: 0, draws: 0, total: 0) }

      it "returns win_rate of 0 without division by zero" do
        expect(described_class.new(stat).as_json[:win_rate]).to eq(0)
      end
    end

    context "when totals are returned as strings (query aggregation)" do
      let(:stat) { build_stat(wins: "7", losses: "2", draws: "1", total: "10") }

      it "coerces wins to integer" do
        expect(described_class.new(stat).as_json[:wins]).to eq(7)
      end

      it "calculates win_rate correctly from string values" do
        expect(described_class.new(stat).as_json[:win_rate]).to eq(70.0)
      end
    end
  end

  describe ".many" do
    let(:stat1) { build_stat(wins: 5, losses: 2, draws: 0, total: 7, game_name: "Chess") }
    let(:stat2) { build_stat(wins: 3, losses: 5, draws: 1, total: 9, game_name: "Royale") }

    it "returns an array of serialized stat hashes" do
      result = described_class.many([ stat1, stat2 ])
      expect(result.map { |h| h[:game_name] }).to contain_exactly("Chess", "Royale")
    end

    it "returns an empty array for an empty collection" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "win_rate edge cases" do
    it "returns 0.0 when all games are losses" do
      stat = build_stat(wins: 0, losses: 5, draws: 0, total: 5)
      expect(described_class.new(stat).as_json[:win_rate]).to eq(0.0)
    end

    it "handles repeating decimals (1 win / 3 total = 33.3)" do
      stat = build_stat(wins: 1, losses: 2, draws: 0, total: 3)
      expect(described_class.new(stat).as_json[:win_rate]).to eq(33.3)
    end

    it "returns 100.0 for a single win" do
      stat = build_stat(wins: 1, losses: 0, draws: 0, total: 1)
      expect(described_class.new(stat).as_json[:win_rate]).to eq(100.0)
    end
  end
end
