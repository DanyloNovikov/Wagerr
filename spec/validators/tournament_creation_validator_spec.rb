# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentCreationValidator do
  subject(:validator) { described_class.new }

  let!(:token) { create(:token) }
  let(:user) { create(:user) }
  let(:game) { create(:game) }

  def valid_params(overrides = {})
    {
      user: user,
      game: game,
      token: token,
      title: "Summer Championship",
      max_participants: 8,
      entry_fee_wei: "1000000000000000000",
      prize_pool_model: "per_match"
    }.merge(overrides)
  end

  describe "#validate!" do
    context "when tournament creation is disabled via feature flag" do
      let!(:flag) { create(:feature_flag, :tournament, :disabled) }

      it "raises ValidationError with a disabled message" do
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Tournament creation is temporarily disabled")
          end
      end

    end

    context "when tournament creation is enabled via feature flag" do
      let!(:flag) { create(:feature_flag, :tournament) }

      it "passes normally with valid params" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "with fully valid params" do
      it "returns true" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "user authentication and trust" do
      it "raises when user is nil" do
        expect { validator.validate!(valid_params(user: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Authentication required")
          end
      end

      it "raises when user cannot create a match (low trust / banned)" do
        restricted = create(:user, trust_score: 10)
        expect { validator.validate!(valid_params(user: restricted)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("restricted")
          end
      end
    end

    context "title" do
      it "raises when title is blank" do
        expect { validator.validate!(valid_params(title: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:title]).to eq("Please enter a tournament title")
          end
      end

      it "raises when title is too short (1 char)" do
        expect { validator.validate!(valid_params(title: "X")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:title]).to include("too short")
          end
      end

      it "raises when title exceeds 60 characters" do
        expect { validator.validate!(valid_params(title: "A" * 61)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:title]).to include("too long")
          end
      end

      it "passes at exactly 2 characters" do
        expect(validator.validate!(valid_params(title: "Go"))).to be true
      end

      it "passes at exactly 60 characters" do
        expect(validator.validate!(valid_params(title: "A" * 60))).to be true
      end
    end

    context "game" do
      it "raises when game is nil" do
        expect { validator.validate!(valid_params(game: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:game]).to eq("Please select a game")
          end
      end

      it "raises when game is inactive" do
        inactive_game = create(:game, active: false)
        expect { validator.validate!(valid_params(game: inactive_game)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:game]).to eq("Please select a game")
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

    context "max_participants" do
      it "passes for each allowed size" do
        [ 4, 8, 16, 32 ].each do |size|
          expect(validator.validate!(valid_params(max_participants: size))).to be true
        end
      end

      it "raises for a disallowed size" do
        expect { validator.validate!(valid_params(max_participants: 5)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:max_participants]).to eq("Must be 4, 8, 16, or 32")
          end
      end

      it "raises when max_participants is 1" do
        expect { validator.validate!(valid_params(max_participants: 1)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:max_participants]).to be_present
          end
      end

      it "raises when max_participants is nil" do
        expect { validator.validate!(valid_params(max_participants: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:max_participants]).to be_present
          end
      end
    end

    context "entry_fee_wei" do
      it "raises when entry_fee_wei is blank" do
        expect { validator.validate!(valid_params(entry_fee_wei: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:entry_fee_wei]).to eq("Please enter an entry fee")
          end
      end

      it "raises when entry_fee_wei is zero" do
        expect { validator.validate!(valid_params(entry_fee_wei: "0")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:entry_fee_wei]).to eq("Entry fee must be greater than zero")
          end
      end

      it "passes with a positive value" do
        expect(validator.validate!(valid_params(entry_fee_wei: "1"))).to be true
      end
    end

    context "prize_pool_model" do
      it "passes for per_match" do
        expect(validator.validate!(valid_params(prize_pool_model: "per_match"))).to be true
      end

      it "passes for pooled" do
        expect(validator.validate!(valid_params(prize_pool_model: "pooled"))).to be true
      end

      it "raises for an invalid model" do
        expect { validator.validate!(valid_params(prize_pool_model: "other")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:prize_pool_model]).to eq("Must be per_match or pooled")
          end
      end

      it "raises when prize_pool_model is nil" do
        expect { validator.validate!(valid_params(prize_pool_model: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:prize_pool_model]).to be_present
          end
      end
    end
  end

  describe "#valid?" do
    it "returns true for valid params" do
      expect(validator.valid?(valid_params)).to be true
    end

    it "returns false and exposes errors without raising" do
      validator.valid?(valid_params(title: nil))
      expect(validator.errors[:title]).to be_present
    end
  end
end
