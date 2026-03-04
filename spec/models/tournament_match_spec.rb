# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentMatch, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:tournament) }
    it { is_expected.to belong_to(:match).optional }
    it { is_expected.to belong_to(:player1_participant).class_name("TournamentParticipant").optional }
    it { is_expected.to belong_to(:player2_participant).class_name("TournamentParticipant").optional }
    it { is_expected.to belong_to(:winner_participant).class_name("TournamentParticipant").optional }
    it { is_expected.to belong_to(:next_match).class_name("TournamentMatch").optional }
    it { is_expected.to have_many(:previous_matches).class_name("TournamentMatch") }
  end

  describe "#both_players_ready?" do
    let(:tournament) { create(:tournament) }
    let(:p1) { create(:tournament_participant, tournament: tournament) }
    let(:p2) { create(:tournament_participant, tournament: tournament) }

    it "returns true when both player slots are filled" do
      tm = create(:tournament_match, tournament: tournament,
                  player1_participant: p1, player2_participant: p2)
      expect(tm.both_players_ready?).to be(true)
    end

    it "returns false when player1 slot is empty" do
      tm = create(:tournament_match, tournament: tournament,
                  player1_participant: nil, player2_participant: p2)
      expect(tm.both_players_ready?).to be(false)
    end

    it "returns false when player2 slot is empty" do
      tm = create(:tournament_match, tournament: tournament,
                  player1_participant: p1, player2_participant: nil)
      expect(tm.both_players_ready?).to be(false)
    end

    it "returns false when both slots are empty" do
      tm = create(:tournament_match, tournament: tournament)
      expect(tm.both_players_ready?).to be(false)
    end
  end

  describe "#final?" do
    let(:tournament) { create(:tournament) }

    it "returns true when next_match_id is nil" do
      tm = create(:tournament_match, tournament: tournament, next_match_id: nil)
      expect(tm.final?).to be(true)
    end

    it "returns false when next_match_id is present" do
      final_match = create(:tournament_match, tournament: tournament, round_number: 2, slot_number: 1)
      semi = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1,
                    next_match: final_match)
      expect(semi.final?).to be(false)
    end
  end

  describe "#fill_player_slot!" do
    let(:tournament) { create(:tournament) }
    let(:p1) { create(:tournament_participant, tournament: tournament) }
    let(:p2) { create(:tournament_participant, tournament: tournament) }

    it "fills player1 slot when it is empty" do
      tm = create(:tournament_match, tournament: tournament)
      tm.fill_player_slot!(p1)
      expect(tm.reload.player1_participant_id).to eq(p1.id)
    end

    it "fills player2 slot when player1 is already filled" do
      tm = create(:tournament_match, tournament: tournament, player1_participant: p1)
      tm.fill_player_slot!(p2)
      expect(tm.reload.player2_participant_id).to eq(p2.id)
    end

    it "persists the change to the database" do
      tm = create(:tournament_match, tournament: tournament)
      tm.fill_player_slot!(p1)
      expect(TournamentMatch.find(tm.id).player1_participant_id).to eq(p1.id)
    end

    it "raises when both slots are already filled" do
      tm = create(:tournament_match, tournament: tournament,
                  player1_participant: p1, player2_participant: p2)
      extra = create(:tournament_participant, tournament: tournament)
      expect { tm.fill_player_slot!(extra) }.to raise_error(RuntimeError, /Both player slots already filled/)
    end
  end
end
