# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentRegistrationValidator do
  subject(:validator) { described_class.new }

  let(:user) { create(:user, trust_score: 50) }
  let(:tournament) { create(:tournament, :registration) }

  def valid_params(overrides = {})
    {
      user: user,
      tournament: tournament,
      in_game_name: "TopPlayer"
    }.merge(overrides)
  end

  describe "#validate!" do
    context "with fully valid params" do
      it "returns true" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "user authentication" do
      it "raises when user is nil" do
        expect { validator.validate!(valid_params(user: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Authentication required")
          end
      end
    end

    context "banned user" do
      it "raises when user is banned" do
        banned = create(:user, :banned, trust_score: 50)
        expect { validator.validate!(valid_params(user: banned)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Your account is banned")
          end
      end
    end

    context "trust score threshold" do
      it "raises when trust score is below the threshold" do
        low_trust = create(:user, trust_score: Trust::ScoreCalculator::MATCH_CREATION_THRESHOLD - 1)
        expect { validator.validate!(valid_params(user: low_trust)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Your trust score is too low to join tournaments")
          end
      end

      it "passes when trust score equals the threshold" do
        threshold_user = create(:user, trust_score: Trust::ScoreCalculator::MATCH_CREATION_THRESHOLD)
        expect(validator.validate!(valid_params(user: threshold_user))).to be true
      end
    end

    context "tournament registration status" do
      it "raises when tournament is not in registration state" do
        draft_tournament = create(:tournament, status: "draft")
        expect { validator.validate!(valid_params(tournament: draft_tournament)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Tournament is not accepting registrations")
          end
      end

      it "raises when tournament is in_progress" do
        in_progress = create(:tournament, :in_progress)
        expect { validator.validate!(valid_params(tournament: in_progress)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Tournament is not accepting registrations")
          end
      end

      it "raises when tournament is nil" do
        expect { validator.validate!(valid_params(tournament: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Tournament is not accepting registrations")
          end
      end
    end

    context "tournament capacity" do
      it "raises when tournament is full" do
        # Fill a 4-person tournament to capacity
        small_tournament = create(:tournament, :registration, max_participants: 4)
        4.times { create(:tournament_participant, tournament: small_tournament) }

        expect { validator.validate!(valid_params(tournament: small_tournament)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Tournament is full")
          end
      end
    end

    context "duplicate registration" do
      it "raises when user is already registered" do
        create(:tournament_participant, tournament: tournament, user: user, in_game_name: "AlreadyIn")
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("You are already registered for this tournament")
          end
      end
    end

    context "in_game_name" do
      it "raises when in_game_name is blank" do
        expect { validator.validate!(valid_params(in_game_name: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:in_game_name]).to eq("Please enter your in-game name")
          end
      end

      it "raises when in_game_name is too short" do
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

      it "passes at exactly 2 characters" do
        expect(validator.validate!(valid_params(in_game_name: "OK"))).to be true
      end
    end
  end

  describe "#valid?" do
    it "returns true for valid params" do
      expect(validator.valid?(valid_params)).to be true
    end

    it "returns false and populates #errors without raising" do
      validator.valid?(valid_params(in_game_name: nil))
      expect(validator.errors[:in_game_name]).to be_present
    end
  end
end
