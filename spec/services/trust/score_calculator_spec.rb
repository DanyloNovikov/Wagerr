# frozen_string_literal: true

require "rails_helper"

RSpec.describe Trust::ScoreCalculator do
  subject(:calculator) { described_class.new(user: user, event: event) }

  let(:user) { create(:user, trust_score: initial_score, banned: false) }
  let(:initial_score) { 50.0 }

  describe "#call" do
    context "with :clean_match event (+1.0)" do
      let(:event) { :clean_match }

      it "increases trust_score by 1.0" do
        expect { calculator.call }.to change { user.reload.trust_score }.from(50.0).to(51.0)
      end

      it "returns the new score" do
        expect(calculator.call).to eq(51.0)
      end
    end

    context "with :dispute_won event (+2.0)" do
      let(:event) { :dispute_won }

      it "increases trust_score by 2.0" do
        expect { calculator.call }.to change { user.reload.trust_score }.from(50.0).to(52.0)
      end

      it "returns the new score" do
        expect(calculator.call).to eq(52.0)
      end
    end

    context "with :dispute_lost event (-10.0)" do
      let(:event) { :dispute_lost }

      it "decreases trust_score by 10.0" do
        expect { calculator.call }.to change { user.reload.trust_score }.from(50.0).to(40.0)
      end

      it "returns the new score" do
        expect(calculator.call).to eq(40.0)
      end
    end

    context "with :fraud_detected event (-15.0)" do
      let(:event) { :fraud_detected }

      it "decreases trust_score by 15.0" do
        expect { calculator.call }.to change { user.reload.trust_score }.from(50.0).to(35.0)
      end

      it "returns the new score" do
        expect(calculator.call).to eq(35.0)
      end
    end

    context "with :api_mismatch event (-20.0)" do
      let(:event) { :api_mismatch }

      it "decreases trust_score by 20.0" do
        expect { calculator.call }.to change { user.reload.trust_score }.from(50.0).to(30.0)
      end

      it "returns the new score" do
        expect(calculator.call).to eq(30.0)
      end
    end

    context "with an unknown event (0.0 adjustment)" do
      let(:event) { :nonexistent_event }

      it "does not change the trust_score" do
        expect { calculator.call }.not_to change { user.reload.trust_score }
      end

      it "returns the unchanged score" do
        expect(calculator.call).to eq(50.0)
      end
    end

    describe "score clamping" do
      context "when score would exceed 100.0" do
        let(:initial_score) { 99.5 }
        let(:event) { :clean_match }

        it "clamps score at 100.0" do
          expect { calculator.call }.to change { user.reload.trust_score }.to(100.0)
        end

        it "returns 100.0" do
          expect(calculator.call).to eq(100.0)
        end
      end

      context "when score would go below 0.0" do
        let(:initial_score) { 5.0 }
        let(:event) { :api_mismatch }

        it "clamps score at 0.0" do
          expect { calculator.call }.to change { user.reload.trust_score }.to(0.0)
        end

        it "returns 0.0" do
          expect(calculator.call).to eq(0.0)
        end
      end
    end

    describe "auto-ban behaviour" do
      context "when score drops below AUTO_BAN_THRESHOLD (10.0)" do
        let(:initial_score) { 15.0 }
        let(:event) { :fraud_detected }

        it "bans the user" do
          expect { calculator.call }.to change { user.reload.banned? }.from(false).to(true)
        end

        it "sets a ban_reason mentioning the threshold" do
          calculator.call
          expect(user.reload.ban_reason).to include("10.0")
        end
      end

      context "when score drops to exactly the AUTO_BAN_THRESHOLD" do
        let(:initial_score) { 25.0 }
        let(:event) { :fraud_detected }

        it "does not ban the user (threshold is exclusive)" do
          calculator.call
          expect(user.reload.banned?).to be(false)
        end
      end

      context "when user is already banned" do
        let(:user) { create(:user, trust_score: 15.0, banned: true, ban_reason: "prior reason") }
        let(:event) { :fraud_detected }

        it "does not call update! for banned again" do
          calculator.call
          expect(user.reload.ban_reason).to eq("prior reason")
        end
      end
    end

    context "when score is already 100 and clean_match fires" do
      let(:initial_score) { 100.0 }
      let(:event) { :clean_match }

      it "stays at 100.0" do
        expect { calculator.call }.not_to change { user.reload.trust_score }
      end
    end

    context "when score is already 0 and dispute_lost fires" do
      let(:initial_score) { 0.0 }
      let(:event) { :dispute_lost }

      it "stays at 0.0" do
        expect { calculator.call }.not_to change { user.reload.trust_score }
      end
    end
  end

  describe "constants" do
    it "defines AUTO_BAN_THRESHOLD as 10.0" do
      expect(described_class::AUTO_BAN_THRESHOLD).to eq(10.0)
    end

    it "defines MATCH_CREATION_THRESHOLD as 30.0" do
      expect(described_class::MATCH_CREATION_THRESHOLD).to eq(30.0)
    end

    it "defines all expected event adjustments" do
      expect(described_class::ADJUSTMENTS.keys).to contain_exactly(
        :clean_match, :fraud_detected, :dispute_lost, :dispute_won, :api_mismatch
      )
    end
  end
end
