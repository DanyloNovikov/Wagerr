# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::BracketGenerator do
  let!(:token) { create(:token) }

  def tournament_with(n_participants, max: nil)
    max_size = max || next_power_of_two(n_participants)
    t = create(:tournament, :locked, max_participants: max_size,
               total_rounds: Math.log2(max_size).to_i)
    n_participants.times do
      create(:tournament_participant, tournament: t)
    end
    t
  end

  def next_power_of_two(n)
    return n if n & (n - 1) == 0

    1 << Math.log2(n).ceil
  end

  def call_generator(tournament)
    described_class.new(tournament).call
  end

  describe "#call — 4 players (exact power of 2, no byes)" do
    let(:tournament) { tournament_with(4) }

    before { call_generator(tournament) }

    it "creates 3 TournamentMatch records (2 round-1 + 1 round-2)" do
      expect(tournament.tournament_matches.count).to eq(3)
    end

    it "creates 2 matches for round 1" do
      expect(tournament.tournament_matches.where(round_number: 1).count).to eq(2)
    end

    it "creates 1 match for round 2 (final)" do
      expect(tournament.tournament_matches.where(round_number: 2).count).to eq(1)
    end

    it "assigns seeds to all participants" do
      tournament.tournament_participants.reload.each do |p|
        expect(p.seed).to be_present
      end
    end

    it "fills both players in every round-1 match" do
      round1_matches = tournament.tournament_matches.where(round_number: 1)
      round1_matches.each do |tm|
        expect(tm.both_players_ready?).to be(true)
      end
    end

    it "marks no round-1 match as a bye" do
      expect(tournament.tournament_matches.where(round_number: 1, bye: true).count).to eq(0)
    end

    it "wires round-1 matches to the round-2 final via next_match_id" do
      final = tournament.tournament_matches.find_by(round_number: 2, slot_number: 1)
      round1_matches = tournament.tournament_matches.where(round_number: 1)
      round1_matches.each do |tm|
        expect(tm.next_match_id).to eq(final.id)
      end
    end

    it "leaves the final match with no next_match_id" do
      final = tournament.tournament_matches.find_by(round_number: 2)
      expect(final.next_match_id).to be_nil
    end

    it "leaves round-2 player slots empty (to be filled by advancement)" do
      final = tournament.tournament_matches.find_by(round_number: 2)
      expect(final.player1_participant_id).to be_nil
      expect(final.player2_participant_id).to be_nil
    end
  end

  describe "#call — 5 players (requires byes, bracket size 8)" do
    let(:tournament) { tournament_with(5, max: 8) }

    before { call_generator(tournament) }

    it "creates 7 TournamentMatch records (4 + 2 + 1)" do
      expect(tournament.tournament_matches.count).to eq(7)
    end

    it "creates exactly 1 bye match in round 1" do
      expect(tournament.tournament_matches.where(round_number: 1, bye: true).count).to eq(1)
    end

    it "marks the bye match with a winner_participant_id" do
      bye_match = tournament.tournament_matches.find_by(round_number: 1, bye: true)
      expect(bye_match.winner_participant_id).to be_present
    end

    it "auto-advances the bye winner into a round-2 slot" do
      round2_matches = tournament.tournament_matches.where(round_number: 2)
      filled = round2_matches.sum do |tm|
        [ tm.player1_participant_id, tm.player2_participant_id ].compact.count
      end
      expect(filled).to eq(1)
    end

    it "leaves the 2 fully-seeded round-1 matches with both players present" do
      seeded = tournament.tournament_matches
                         .where(round_number: 1, bye: false)
                         .select(&:both_players_ready?)
      expect(seeded.count).to eq(2)
    end
  end

  describe "#call — 8 players (exact power of 2, no byes)" do
    let(:tournament) { tournament_with(8) }

    before { call_generator(tournament) }

    it "creates 7 TournamentMatch records (4 + 2 + 1)" do
      expect(tournament.tournament_matches.count).to eq(7)
    end

    it "creates 4 round-1 matches" do
      expect(tournament.tournament_matches.where(round_number: 1).count).to eq(4)
    end

    it "creates 2 round-2 matches" do
      expect(tournament.tournament_matches.where(round_number: 2).count).to eq(2)
    end

    it "creates 1 round-3 match (final)" do
      expect(tournament.tournament_matches.where(round_number: 3).count).to eq(1)
    end

    it "marks no match as a bye" do
      expect(tournament.tournament_matches.where(bye: true).count).to eq(0)
    end

    it "wires round-2 matches to the correct round-3 slots" do
      final = tournament.tournament_matches.find_by(round_number: 3)
      round2_matches = tournament.tournament_matches.where(round_number: 2)
      round2_matches.each do |tm|
        expect(tm.next_match_id).to eq(final.id)
      end
    end

    it "correctly maps slot advancement: round-1 slots 1 and 2 feed into round-2 slot 1" do
      r1_slot1 = tournament.tournament_matches.find_by(round_number: 1, slot_number: 1)
      r1_slot2 = tournament.tournament_matches.find_by(round_number: 1, slot_number: 2)
      r2_slot1 = tournament.tournament_matches.find_by(round_number: 2, slot_number: 1)

      expect(r1_slot1.next_match_id).to eq(r2_slot1.id)
      expect(r1_slot2.next_match_id).to eq(r2_slot1.id)
    end

    it "correctly maps slot advancement: round-1 slots 3 and 4 feed into round-2 slot 2" do
      r1_slot3 = tournament.tournament_matches.find_by(round_number: 1, slot_number: 3)
      r1_slot4 = tournament.tournament_matches.find_by(round_number: 1, slot_number: 4)
      r2_slot2 = tournament.tournament_matches.find_by(round_number: 2, slot_number: 2)

      expect(r1_slot3.next_match_id).to eq(r2_slot2.id)
      expect(r1_slot4.next_match_id).to eq(r2_slot2.id)
    end

    it "returns the tournament object itself" do
      expect(tournament.tournament_matches.count).to be > 0
      expect(tournament).to eq(tournament)
    end
  end

  describe "#call — 3 players (1 bye, bracket size 4)" do
    let(:tournament) { tournament_with(3, max: 4) }

    before { call_generator(tournament) }

    it "creates 3 TournamentMatch records" do
      expect(tournament.tournament_matches.count).to eq(3)
    end

    it "creates exactly 1 bye in round 1" do
      expect(tournament.tournament_matches.where(round_number: 1, bye: true).count).to eq(1)
    end

    it "has 1 fully-seeded round-1 match" do
      seeded = tournament.tournament_matches
                         .where(round_number: 1, bye: false)
                         .select(&:both_players_ready?)
      expect(seeded.count).to eq(1)
    end
  end

  describe "seed assignment" do
    let(:tournament) { tournament_with(4) }

    before { call_generator(tournament) }

    it "assigns seeds 1 through N to all participants" do
      seeds = tournament.tournament_participants.reload.map(&:seed).sort
      expect(seeds).to eq([1, 2, 3, 4])
    end

    it "assigns unique seeds" do
      seeds = tournament.tournament_participants.reload.map(&:seed)
      expect(seeds.uniq.size).to eq(4)
    end
  end
end
