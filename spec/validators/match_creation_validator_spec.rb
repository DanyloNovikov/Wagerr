# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchCreationValidator do
  subject(:validator) { described_class.new }

  let!(:token) { create(:token) }
  let(:user) { create(:user) }

  def valid_params(overrides = {})
    {
      user: user,
      token: token,
      game_slug: "chess",
      wager_amount: "100",
      in_game_name: "GrandMaster"
    }.merge(overrides)
  end

  describe "#validate!" do
    context "when match creation is disabled via feature flag" do
      let!(:flag) { create(:feature_flag, :match, :disabled) }

      it "raises ValidationError with a disabled message" do
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Match creation is temporarily disabled")
          end
      end

    end

    context "when match creation is enabled via feature flag" do
      let!(:flag) { create(:feature_flag, :match) }

      it "passes normally with valid params" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "with fully valid params" do
      it "returns true" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "user restriction" do
      it "raises when user is nil" do
        expect { validator.validate!(valid_params(user: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("Authentication required")
          end
      end

      it "raises when user is banned (can_create_match? returns false)" do
        banned_user = create(:user, :banned)
        expect { validator.validate!(valid_params(user: banned_user)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("restricted")
          end
      end

      it "raises when user has low trust score" do
        low_trust_user = create(:user, trust_score: 10)
        expect { validator.validate!(valid_params(user: low_trust_user)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("restricted")
          end
      end
    end

    context "game_slug" do
      it "raises when game_slug is nil" do
        expect { validator.validate!(valid_params(game_slug: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:game_slug]).to eq("Please select a game")
          end
      end

      it "raises when game_slug is blank string" do
        expect { validator.validate!(valid_params(game_slug: "")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:game_slug]).to eq("Please select a game")
          end
      end
    end

    context "currency / token" do
      it "raises when token is nil" do
        expect { validator.validate!(valid_params(token: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:currency]).to eq("Please select a valid currency")
          end
      end

      it "raises when token is inactive" do
        inactive_token = create(:token, :inactive)
        expect { validator.validate!(valid_params(token: inactive_token)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:currency]).to eq("This currency is not available")
          end
      end
    end

    context "wager_amount" do
      it "raises when wager_amount is nil" do
        expect { validator.validate!(valid_params(wager_amount: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:wager_amount]).to eq("Please enter a wager amount")
          end
      end

      it "raises when wager_amount is zero" do
        expect { validator.validate!(valid_params(wager_amount: "0")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:wager_amount]).to eq("Wager must be greater than zero")
          end
      end

      it "raises when wager_amount is negative" do
        expect { validator.validate!(valid_params(wager_amount: "-5")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:wager_amount]).to eq("Wager must be greater than zero")
          end
      end

      it "passes with a positive wager_amount" do
        expect(validator.validate!(valid_params(wager_amount: "1"))).to be true
      end
    end

    context "in_game_name" do
      it "raises when in_game_name is blank" do
        expect { validator.validate!(valid_params(in_game_name: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:in_game_name]).to eq("Please enter your in-game name")
          end
      end

      it "raises when in_game_name is too short (1 char)" do
        expect { validator.validate!(valid_params(in_game_name: "X")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:in_game_name]).to include("too short")
          end
      end

      it "raises when in_game_name exceeds 50 characters" do
        expect { validator.validate!(valid_params(in_game_name: "A" * 51)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:in_game_name]).to include("too long")
          end
      end

      it "passes at exactly 2 characters (boundary)" do
        expect(validator.validate!(valid_params(in_game_name: "XY"))).to be true
      end

      it "passes at exactly 50 characters (boundary)" do
        expect(validator.validate!(valid_params(in_game_name: "A" * 50))).to be true
      end
    end
  end

  describe "#valid?" do
    it "returns true for valid params without raising" do
      expect(validator.valid?(valid_params)).to be true
    end

    it "returns false and populates #errors for invalid params" do
      validator.valid?(valid_params(game_slug: nil))
      expect(validator.errors[:game_slug]).to eq("Please select a game")
    end
  end
end
