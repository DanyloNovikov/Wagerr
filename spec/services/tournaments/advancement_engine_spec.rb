# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::AdvancementEngine do
  let!(:token) { create(:token) }
  let(:game) { create(:game) }

  def build_tournament_with_bracket
    tournament = create(:tournament, :in_progress, game: game, max_participants: 4, total_rounds: 2)

    p1 = create(:tournament_participant, tournament: tournament)
    p2 = create(:tournament_participant, tournament: tournament)
    p3 = create(:tournament_participant, tournament: tournament)
    p4 = create(:tournament_participant, tournament: tournament)

    final = create(:tournament_match, tournament: tournament, round_number: 2, slot_number: 1)

    semi1 = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1,
                   player1_participant: p1, player2_participant: p2, next_match: final)
    semi2 = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 2,
                   player1_participant: p3, player2_participant: p4, next_match: final)

    { tournament: tournament, final: final, semi1: semi1, semi2: semi2,
      p1: p1, p2: p2, p3: p3, p4: p4 }
  end

  def call_engine(tournament_match:, winner_participant:, skip_broadcast: true)
    described_class.new(
      tournament_match: tournament_match,
      winner_participant: winner_participant,
      skip_broadcast: skip_broadcast
    ).call
  end

  describe "#call — non-final match (winner advances)" do
    it "sets the winner_participant_id on the tournament_match" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      expect(data[:semi1].reload.winner_participant_id).to eq(data[:p1].id)
    end

    it "fills the winner into the next match player slot" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      final = data[:final].reload
      expect([ final.player1_participant_id, final.player2_participant_id ]).to include(data[:p1].id)
    end

    it "marks the loser as eliminated at the current round" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      expect(data[:p2].reload.eliminated_at_round).to eq(1)
    end

    it "does not mark the winner as eliminated" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      expect(data[:p1].reload.eliminated_at_round).to be_nil
    end

    it "is idempotent: calling twice does not change the result" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p2])
      expect(data[:semi1].reload.winner_participant_id).to eq(data[:p1].id)
    end

    it "updates current_round on the tournament when the round is fully complete" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      call_engine(tournament_match: data[:semi2], winner_participant: data[:p3])
      expect(data[:tournament].reload.current_round).to eq(1)
    end

    context "when both players are ready in the next match after advancement" do
      it "creates a Match record for the next tournament_match" do
        data = build_tournament_with_bracket

        expect {
          call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
          call_engine(tournament_match: data[:semi2], winner_participant: data[:p3])
        }.to change(Match, :count).by(1)
      end
    end
  end

  describe "#call — final match (tournament completes)" do
    it "sets the tournament winner to the winning participant's user" do
      data = build_tournament_with_bracket

      data[:final].update!(player1_participant: data[:p1], player2_participant: data[:p2])

      call_engine(tournament_match: data[:final], winner_participant: data[:p1])

      expect(data[:tournament].reload.winner).to eq(data[:p1].user)
    end

    it "transitions the tournament to completed status" do
      data = build_tournament_with_bracket
      data[:final].update!(player1_participant: data[:p1], player2_participant: data[:p2])

      call_engine(tournament_match: data[:final], winner_participant: data[:p1])

      expect(data[:tournament].reload).to be_completed
    end

    it "records completed_at on the tournament" do
      data = build_tournament_with_bracket
      data[:final].update!(player1_participant: data[:p1], player2_participant: data[:p2])

      freeze_time do
        call_engine(tournament_match: data[:final], winner_participant: data[:p1])
        expect(data[:tournament].reload.completed_at).to be_within(1.second).of(Time.current)
      end
    end

    it "calls Trust::ScoreCalculator with :clean_match for the winner" do
      data = build_tournament_with_bracket
      data[:final].update!(player1_participant: data[:p1], player2_participant: data[:p2])

      expect(Trust::ScoreCalculator).to receive(:new)
        .with(user: data[:p1].user, event: :clean_match)
        .and_call_original

      call_engine(tournament_match: data[:final], winner_participant: data[:p1])
    end
  end

  describe "#call — broadcast behavior" do
    it "calls broadcast_bracket_update when skip_broadcast is false" do
      data = build_tournament_with_bracket
      expect(data[:tournament]).to receive(:broadcast_bracket_update)

      described_class.new(
        tournament_match: data[:semi1],
        winner_participant: data[:p1],
        skip_broadcast: false
      ).call
    end

    it "does not call broadcast_bracket_update when skip_broadcast is true" do
      data = build_tournament_with_bracket
      expect(data[:tournament]).not_to receive(:broadcast_bracket_update)

      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
    end
  end

  describe "validation" do
    it "raises ArgumentError when winner is not a player in the match" do
      data = build_tournament_with_bracket
      outsider = create(:tournament_participant, tournament: data[:tournament])

      expect {
        call_engine(tournament_match: data[:semi1], winner_participant: outsider)
      }.to raise_error(ArgumentError, /not a player/)
    end
  end

  describe "round progression" do
    it "keeps current_round unchanged when only one semi is resolved" do
      data = build_tournament_with_bracket
      original_round = data[:tournament].current_round
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      expect(data[:tournament].reload.current_round).to eq(original_round)
    end
  end

  describe "loser elimination" do
    it "marks player2 as eliminated when player1 wins" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p1])
      expect(data[:p2].reload.eliminated_at_round).to eq(1)
    end

    it "marks player1 as eliminated when player2 wins" do
      data = build_tournament_with_bracket
      call_engine(tournament_match: data[:semi1], winner_participant: data[:p2])
      expect(data[:p1].reload.eliminated_at_round).to eq(1)
    end
  end
end
