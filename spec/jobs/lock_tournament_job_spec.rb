# frozen_string_literal: true

require "rails_helper"

RSpec.describe LockTournamentJob, type: :job do
  let!(:token) { create(:token) }
  let(:game) { create(:game) }

  def full_registration_tournament
    tournament = create(:tournament, :registration, game: game, max_participants: 4, total_rounds: 2)
    create_list(:tournament_participant, 4, tournament: tournament)
    tournament
  end

  describe "when tournament_id does not exist" do
    it "raises ActiveRecord::RecordNotFound" do
      expect { described_class.new.perform(999_999) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "retry configuration" do
    it "retries on StandardError" do
      rescues = described_class.rescue_handlers.map(&:first)
      expect(rescues).to include("StandardError")
    end
  end

  describe "#perform" do
    it "locks the tournament bracket" do
      tournament = full_registration_tournament
      described_class.new.perform(tournament.id)
      expect(tournament.reload).to be_in_progress
    end

    it "transitions through locked → in_progress" do
      tournament = full_registration_tournament
      described_class.new.perform(tournament.id)
      expect(tournament.reload.status).to eq("in_progress")
    end

    it "generates tournament match records via BracketGenerator" do
      tournament = full_registration_tournament
      expect {
        described_class.new.perform(tournament.id)
      }.to change(TournamentMatch, :count).by(3) # 4-player: 2 + 1
    end

    it "creates a Match record for each ready round-1 non-bye slot" do
      tournament = full_registration_tournament
      expect {
        described_class.new.perform(tournament.id)
      }.to change(Match, :count).by(2) # 4 players → 2 round-1 matches
    end

    it "sets current_round to 1" do
      tournament = full_registration_tournament
      described_class.new.perform(tournament.id)
      expect(tournament.reload.current_round).to eq(1)
    end

    it "sets started_at on the tournament" do
      tournament = full_registration_tournament
      freeze_time do
        described_class.new.perform(tournament.id)
        expect(tournament.reload.started_at).to be_within(1.second).of(Time.current)
      end
    end

    it "calls broadcast_bracket_update on the tournament" do
      tournament = full_registration_tournament
      allow_any_instance_of(Tournament).to receive(:broadcast_bracket_update)

      expect_any_instance_of(Tournament).to receive(:broadcast_bracket_update)
      described_class.new.perform(tournament.id)
    end

    it "calls broadcast_lobby_remove to hide from lobby" do
      tournament = full_registration_tournament
      allow_any_instance_of(Tournament).to receive(:broadcast_bracket_update) # rubocop:disable RSpec/AnyInstance
      expect_any_instance_of(Tournament).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
      described_class.new.perform(tournament.id)
    end

    context "with an 8-player tournament" do
      def full_8_player_tournament
        t = create(:tournament, :registration, game: game, max_participants: 8, total_rounds: 3)
        create_list(:tournament_participant, 8, tournament: t)
        t
      end

      it "generates 7 tournament match records (4 + 2 + 1)" do
        tournament = full_8_player_tournament
        expect {
          described_class.new.perform(tournament.id)
        }.to change(TournamentMatch, :count).by(7)
      end

      it "creates 4 round-1 Match records" do
        tournament = full_8_player_tournament
        expect {
          described_class.new.perform(tournament.id)
        }.to change(Match, :count).by(4)
      end
    end

    context "when the tournament is not in registration state" do
      it "returns early without changing status" do
        tournament = create(:tournament, :in_progress, game: game)
        described_class.new.perform(tournament.id)
        expect(tournament.reload).to be_in_progress
      end
    end

    context "when the tournament is not full" do
      it "returns early without locking" do
        tournament = create(:tournament, :registration, game: game, max_participants: 4, total_rounds: 2)
        create(:tournament_participant, tournament: tournament) # only 1 of 4

        described_class.new.perform(tournament.id)

        expect(tournament.reload).to be_registration
      end
    end
  end
end
