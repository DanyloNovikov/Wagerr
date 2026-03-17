# frozen_string_literal: true

require "rails_helper"

RSpec.describe MatchJoinValidator do
  subject(:validator) { described_class.new }

  let(:creator) { create(:user) }
  let(:challenger) { create(:user) }
  let(:game) { create(:game) }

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

  describe "opponent_restrictions" do
    let(:chess_profile) do
      { "ratings" => { "blitz" => 900, "bullet" => 850 } }
    end

    let(:supercell_profile) do
      { "trophies" => 4000 }
    end

    context "when match has no opponent_restrictions" do
      it "allows the join without checking profile" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    context "Chess — min_rating" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "min_rating" => 800 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "passes when challenger rating meets the minimum" do
        expect(validator.validate!(valid_params(profile_data: chess_profile))).to be true
      end

      it "raises when challenger best rating is below min_rating" do
        low_profile = { "ratings" => { "blitz" => 500, "bullet" => 480 } }
        expect { validator.validate!(valid_params(profile_data: low_profile)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("below the minimum required (800)")
          end
      end
    end

    context "Chess — max_rating" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "max_rating" => 1200 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises when challenger best rating exceeds max_rating" do
        high_profile = { "ratings" => { "blitz" => 1500, "bullet" => 1400 } }
        expect { validator.validate!(valid_params(profile_data: high_profile)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("exceeds the maximum allowed (1200)")
          end
      end

      it "passes when challenger best rating is at or below max_rating" do
        profile_at_cap = { "ratings" => { "blitz" => 1200, "bullet" => 1100 } }
        expect(validator.validate!(valid_params(profile_data: profile_at_cap))).to be true
      end
    end

    context "Chess — min_rating and max_rating range" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "min_rating" => 500, "max_rating" => 1500 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "passes when challenger rating is within the range" do
        mid_profile = { "ratings" => { "blitz" => 1000, "bullet" => 950 } }
        expect(validator.validate!(valid_params(profile_data: mid_profile))).to be true
      end
    end

    context "Supercell — min_trophies" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "min_trophies" => 3000 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises when challenger trophies are below min_trophies" do
        low_profile = { "trophies" => 2000 }
        expect { validator.validate!(valid_params(profile_data: low_profile)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("below the minimum required (3000)")
          end
      end

      it "passes when challenger trophies meet the minimum" do
        expect(validator.validate!(valid_params(profile_data: supercell_profile))).to be true
      end
    end

    context "Supercell — max_trophies" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "max_trophies" => 6000 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises when challenger trophies exceed max_trophies" do
        high_profile = { "trophies" => 7000 }
        expect { validator.validate!(valid_params(profile_data: high_profile)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("exceed the maximum allowed (6000)")
          end
      end

      it "passes when challenger trophies are at or below max_trophies" do
        expect(validator.validate!(valid_params(profile_data: supercell_profile))).to be true
      end
    end

    context "Supercell — min_trophies and max_trophies range" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "min_trophies" => 3000, "max_trophies" => 6000 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "passes when challenger trophies are within the range" do
        expect(validator.validate!(valid_params(profile_data: supercell_profile))).to be true
      end
    end

    context "when match has restrictions but profile_data is nil" do
      let(:the_match) do
        m = create(:match, game: game, opponent_restrictions: { "min_rating" => 800, "min_trophies" => 3000 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "treats missing rating as 0 and rejects the join" do
        expect { validator.validate!(valid_params(profile_data: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("below the minimum required")
          end
      end
    end
  end
end
