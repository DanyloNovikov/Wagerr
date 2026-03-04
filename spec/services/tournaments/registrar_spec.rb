# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::Registrar do
  let!(:token) { create(:token) }
  let(:tournament) { create(:tournament, :registration, max_participants: 4) }
  let(:user) { create(:user) }

  def call_service(overrides = {})
    described_class.new(
      user: overrides.fetch(:user, user),
      tournament: overrides.fetch(:tournament, tournament),
      in_game_name: overrides.fetch(:in_game_name, "Player#123")
    ).call
  end

  describe "#call" do
    it "creates a TournamentParticipant record" do
      expect { call_service }.to change(TournamentParticipant, :count).by(1)
    end

    it "returns the created participant" do
      participant = call_service
      expect(participant).to be_a(TournamentParticipant)
      expect(participant).to be_persisted
    end

    it "associates the participant with the correct user and tournament" do
      participant = call_service
      expect(participant.user).to eq(user)
      expect(participant.tournament).to eq(tournament)
    end

    it "stores the in_game_name on the participant" do
      participant = call_service(in_game_name: "GrandMaster#99")
      expect(participant.in_game_name).to eq("GrandMaster#99")
    end

    context "when registration fills the tournament" do
      it "enqueues LockTournamentJob" do
        # Create a 4-player tournament with 3 existing participants so the next registration fills it
        full_tournament = create(:tournament, :registration, max_participants: 4, total_rounds: 2)
        3.times { create(:tournament_participant, tournament: full_tournament) }

        expect {
          described_class.new(
            user: user,
            tournament: full_tournament,
            in_game_name: "LastPlayer#1"
          ).call
        }.to have_enqueued_job(LockTournamentJob).with(full_tournament.id)
      end
    end

    context "when registration does not fill the tournament" do
      it "does not enqueue LockTournamentJob" do
        expect { call_service }.not_to have_enqueued_job(LockTournamentJob)
      end
    end

    context "when tournament is not in registration status" do
      it "raises BaseValidator::ValidationError for a draft tournament" do
        draft_tournament = create(:tournament, status: "draft")
        expect {
          call_service(tournament: draft_tournament)
        }.to raise_error(BaseValidator::ValidationError)
      end

      it "raises BaseValidator::ValidationError for an in_progress tournament" do
        in_progress = create(:tournament, :in_progress)
        expect {
          call_service(tournament: in_progress)
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when tournament is full" do
      it "raises BaseValidator::ValidationError" do
        full_tournament = create(:tournament, :registration, max_participants: 4, total_rounds: 2)
        4.times { create(:tournament_participant, tournament: full_tournament) }

        expect {
          call_service(tournament: full_tournament)
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when user is already registered" do
      it "raises BaseValidator::ValidationError" do
        create(:tournament_participant, tournament: tournament, user: user)

        expect {
          call_service
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when user is banned" do
      it "raises BaseValidator::ValidationError" do
        banned_user = create(:user, :banned)
        expect {
          call_service(user: banned_user)
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when user trust score is too low" do
      it "raises BaseValidator::ValidationError" do
        low_trust_user = create(:user, :low_trust)
        expect {
          call_service(user: low_trust_user)
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when in_game_name is blank" do
      it "raises BaseValidator::ValidationError" do
        expect {
          call_service(in_game_name: "")
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when in_game_name is too short" do
      it "raises BaseValidator::ValidationError" do
        expect {
          call_service(in_game_name: "A")
        }.to raise_error(BaseValidator::ValidationError)
      end
    end
  end
end
