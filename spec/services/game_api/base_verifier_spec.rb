# frozen_string_literal: true

require "rails_helper"

RSpec.describe GameApi::BaseVerifier do
  let(:provider) { create(:provider, :chess_com) }
  let(:game) { create(:game, provider: provider) }
  let!(:token) { create(:token) }
  let(:match) { create(:match, game: game, status: "matched", started_at: 1.hour.ago) }
  let(:creator_user) { create(:user) }
  let(:challenger_user) { create(:user) }
  let!(:creator_mp) { create(:match_player, match: match, user: creator_user, role: "creator", in_game_name: "player1") }
  let!(:challenger_mp) { create(:match_player, match: match, user: challenger_user, role: "challenger", in_game_name: "player2") }

  describe "STATUS constants" do
    it "defines STATUS_WINNER_FOUND as 'winner_found'" do
      expect(described_class::STATUS_WINNER_FOUND).to eq("winner_found")
    end

    it "defines STATUS_DRAW as 'draw'" do
      expect(described_class::STATUS_DRAW).to eq("draw")
    end

    it "defines STATUS_NOT_FOUND as 'not_found'" do
      expect(described_class::STATUS_NOT_FOUND).to eq("not_found")
    end

    it "defines STATUS_ERROR as 'error'" do
      expect(described_class::STATUS_ERROR).to eq("error")
    end
  end

  describe "#initialize" do
    subject(:verifier) { described_class.new(match) }

    it "assigns the match" do
      expect(verifier.instance_variable_get(:@match)).to eq(match)
    end

    it "assigns player1 from the match creator_mp" do
      expect(verifier.instance_variable_get(:@player1)).to eq(creator_mp)
    end

    it "assigns player2 from the match challenger_mp" do
      expect(verifier.instance_variable_get(:@player2)).to eq(challenger_mp)
    end
  end

  describe "#verify" do
    it "raises NotImplementedError" do
      expect { described_class.new(match).verify }.to raise_error(NotImplementedError, /Subclasses must implement/)
    end
  end

  describe "#match_started_at" do
    subject(:verifier) { described_class.new(match) }

    context "when started_at is set on the match" do
      let(:start_time) { 2.hours.ago }
      let(:match) { create(:match, game: game, status: "matched", started_at: start_time) }

      it "returns started_at" do
        result = verifier.send(:match_started_at)
        expect(result).to be_within(1.second).of(start_time)
      end
    end

    context "when started_at is nil" do
      let(:match) { create(:match, game: game, status: "matched", started_at: nil) }

      it "falls back to created_at" do
        result = verifier.send(:match_started_at)
        expect(result).to be_within(1.second).of(match.created_at)
      end
    end
  end

  describe "VerificationError" do
    it "is a subclass of StandardError" do
      expect(described_class::VerificationError.ancestors).to include(StandardError)
    end

    it "can be raised with a custom message" do
      expect { raise described_class::VerificationError, "test error" }
        .to raise_error(described_class::VerificationError, "test error")
    end
  end

  describe "STATUS constants uniqueness" do
    it "all four status constants have distinct values" do
      statuses = [
        described_class::STATUS_WINNER_FOUND,
        described_class::STATUS_DRAW,
        described_class::STATUS_NOT_FOUND,
        described_class::STATUS_ERROR
      ]
      expect(statuses.uniq.size).to eq(4)
    end
  end

  describe "#initialize with match without challenger" do
    let(:match_no_challenger) { create(:match, game: game, status: "waiting") }
    let!(:only_creator) { create(:match_player, match: match_no_challenger, user: creator_user, role: "creator", in_game_name: "solo") }

    it "assigns player2 as nil" do
      verifier = described_class.new(match_no_challenger)
      expect(verifier.instance_variable_get(:@player2)).to be_nil
    end

    it "assigns player1 as the creator" do
      verifier = described_class.new(match_no_challenger)
      expect(verifier.instance_variable_get(:@player1)).to eq(only_creator)
    end
  end
end
