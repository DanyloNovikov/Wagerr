# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#match_enabled?" do
    context "when no match feature flag record exists" do
      it "returns true (default allow)" do
        expect(helper.match_enabled?).to be(true)
      end
    end

    context "when the match feature flag is enabled" do
      before { create(:feature_flag, :match) }

      it "returns true" do
        expect(helper.match_enabled?).to be(true)
      end
    end

    context "when the match feature flag is disabled" do
      before { create(:feature_flag, :match, :disabled) }

      it "returns false" do
        expect(helper.match_enabled?).to be(false)
      end
    end

    context "memoization" do
      it "only queries FeatureFlag once across multiple calls" do
        expect(FeatureFlag).to receive(:enabled?).with(FeatureFlag::MATCH).once.and_return(true)

        helper.match_enabled?
        helper.match_enabled?
      end
    end
  end

  describe "#tournament_enabled?" do
    context "when no tournament feature flag record exists" do
      it "returns true (default allow)" do
        expect(helper.tournament_enabled?).to be(true)
      end
    end

    context "when the tournament feature flag is enabled" do
      before { create(:feature_flag, :tournament) }

      it "returns true" do
        expect(helper.tournament_enabled?).to be(true)
      end
    end

    context "when the tournament feature flag is disabled" do
      before { create(:feature_flag, :tournament, :disabled) }

      it "returns false" do
        expect(helper.tournament_enabled?).to be(false)
      end
    end

    context "memoization" do
      it "only queries FeatureFlag once across multiple calls" do
        expect(FeatureFlag).to receive(:enabled?).with(FeatureFlag::TOURNAMENT).once.and_return(true)

        helper.tournament_enabled?
        helper.tournament_enabled?
      end
    end
  end
end
