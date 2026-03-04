# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentParticipant, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:tournament) }
    it { is_expected.to belong_to(:user) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:in_game_name) }

    it "validates uniqueness of user_id scoped to tournament_id" do
      tournament = create(:tournament)
      user = create(:user)
      create(:tournament_participant, tournament: tournament, user: user)

      duplicate = build(:tournament_participant, tournament: tournament, user: user)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:user_id]).to include("already registered for this tournament")
    end

    it "allows the same user to participate in different tournaments" do
      user = create(:user)
      tournament_a = create(:tournament)
      tournament_b = create(:tournament)

      create(:tournament_participant, tournament: tournament_a, user: user)
      participant_b = build(:tournament_participant, tournament: tournament_b, user: user)

      expect(participant_b).to be_valid
    end

    it "allows different users to participate in the same tournament" do
      tournament = create(:tournament)
      user_a = create(:user)
      user_b = create(:user)

      create(:tournament_participant, tournament: tournament, user: user_a)
      participant_b = build(:tournament_participant, tournament: tournament, user: user_b)

      expect(participant_b).to be_valid
    end
  end
end
