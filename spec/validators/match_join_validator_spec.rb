# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchJoinValidator do
  subject(:validator) { described_class.new }

  let(:creator) { create(:user) }
  let(:challenger) { create(:user) }
  let(:game) { create(:game) }

  # Match with a deposited creator player already in place
  let(:the_match) do
    m = create(:match, game: game)
    create(:match_player, match: m, user: creator, role: "creator", deposited: true)
    m
  end

  def valid_params(overrides = {})
    {
      user: challenger,
      match: the_match,
      in_game_name: "Challenger42"
    }.merge(overrides)
  end

  describe "#validate!" do
    context "with fully valid params" do
      it "returns true" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "banned user" do
      it "raises when user is banned" do
        banned = create(:user, :banned)
        expect { validator.validate!(valid_params(user: banned)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Your account is banned")
          end
      end
    end

    context "creator joining own match" do
      it "raises when user is the match creator" do
        expect { validator.validate!(valid_params(user: creator)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Cannot join your own match")
          end
      end
    end

    context "match capacity" do
      it "raises when match is full" do
        # Add a second player to fill the 2-player match
        create(:match_player, match: the_match, user: create(:user), role: "challenger")
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Match is full")
          end
      end
    end

    context "creator deposit requirement" do
      it "raises when creator has not deposited" do
        match_without_deposit = create(:match, game: game)
        create(:match_player, match: match_without_deposit, user: creator,
               role: "creator", deposited: false)
        expect { validator.validate!(valid_params(match: match_without_deposit)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Creator has not deposited yet")
          end
      end

      it "raises when match has no creator match_player at all" do
        empty_match = create(:match, game: game)
        expect { validator.validate!(valid_params(match: empty_match)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Creator has not deposited yet")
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

      it "passes with exactly 2 characters" do
        expect(validator.validate!(valid_params(in_game_name: "OK"))).to be true
      end
    end
  end

  describe "#valid?" do
    it "returns false and exposes errors without raising" do
      validator.valid?(valid_params(in_game_name: nil))
      expect(validator.errors[:in_game_name]).to be_present
    end
  end
end
