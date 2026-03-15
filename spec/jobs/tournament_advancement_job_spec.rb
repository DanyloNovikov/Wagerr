# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentAdvancementJob, type: :job do
  let!(:token) { create(:token) }
  let(:game) { create(:game) }

  def build_settled_match_scenario
    tournament = create(:tournament, :in_progress, game: game, max_participants: 4, total_rounds: 2)

    winner_user = create(:user)
    loser_user = create(:user)

    winner_participant = create(:tournament_participant, tournament: tournament, user: winner_user)
    loser_participant  = create(:tournament_participant, tournament: tournament, user: loser_user)

    final = create(:tournament_match, tournament: tournament, round_number: 2, slot_number: 1,
                   player1_participant: winner_participant, player2_participant: loser_participant)

    match = create(:match, :matched, game: game,
                   metadata: { "tournament_id" => tournament.id, "tournament_match_id" => final.id },
                   winner: winner_user)

    match.submit_result!
    match.verify!
    match.settle!

    final.update!(match: match)

    {
      tournament: tournament,
      match: match,
      final: final,
      winner_user: winner_user,
      winner_participant: winner_participant,
      loser_participant: loser_participant
    }
  end

  describe "when match_id does not exist" do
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
    it "calls AdvancementEngine for a settled match with a tournament_match_id in metadata" do
      data = build_settled_match_scenario
      expect(Tournaments::AdvancementEngine).to receive(:new).and_call_original

      described_class.new.perform(data[:match].id)
    end

    it "sets the winner on the tournament_match" do
      data = build_settled_match_scenario
      described_class.new.perform(data[:match].id)
      expect(data[:final].reload.winner_participant_id).to eq(data[:winner_participant].id)
    end

    it "completes the tournament when the final match settles" do
      data = build_settled_match_scenario
      described_class.new.perform(data[:match].id)
      expect(data[:tournament].reload).to be_completed
    end

    it "is idempotent: running twice does not raise" do
      data = build_settled_match_scenario
      described_class.new.perform(data[:match].id)
      expect { described_class.new.perform(data[:match].id) }.not_to raise_error
    end

    context "when the match has no winner" do
      it "returns early without calling AdvancementEngine" do
        tournament = create(:tournament, :in_progress, game: game)
        final = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1)
        match = create(:match, :matched, game: game,
                       metadata: { "tournament_match_id" => final.id },
                       winner: nil)
        match.submit_result!
        match.verify!
        match.settle!

        expect(Tournaments::AdvancementEngine).not_to receive(:new)
        described_class.new.perform(match.id)
      end
    end

    context "when match metadata has no tournament_match_id" do
      it "returns early without calling AdvancementEngine" do
        match = create(:match, :matched, game: game, metadata: {})
        winner = create(:user)
        match.update!(winner: winner)
        match.submit_result!
        match.verify!
        match.settle!

        expect(Tournaments::AdvancementEngine).not_to receive(:new)
        described_class.new.perform(match.id)
      end
    end

    context "when match is not yet settled" do
      it "returns early without calling AdvancementEngine" do
        tournament = create(:tournament, :in_progress, game: game)
        final = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1)
        match = create(:match, :matched, game: game,
                       metadata: { "tournament_match_id" => final.id })

        expect(Tournaments::AdvancementEngine).not_to receive(:new)
        described_class.new.perform(match.id)
      end
    end

    context "when the match is in verified state (not yet settled)" do
      it "still calls AdvancementEngine" do
        data = build_settled_match_scenario
        data[:match].update_columns(status: "verified")
        expect(Tournaments::AdvancementEngine).to receive(:new).and_call_original
        described_class.new.perform(data[:match].id)
      end
    end

    context "when tournament_match_id in metadata does not exist" do
      it "raises ActiveRecord::RecordNotFound" do
        match = create(:match, :settled, game: game, winner: create(:user),
                       metadata: { "tournament_match_id" => 999_999 })
        expect { described_class.new.perform(match.id) }
          .to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context "when match winner is not a tournament participant" do
      it "raises ActiveRecord::RecordNotFound" do
        tournament = create(:tournament, :in_progress, game: game, max_participants: 4, total_rounds: 2)
        outsider = create(:user) # not a participant
        tm = create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1)
        match = create(:match, :settled, game: game, winner: outsider,
                       metadata: { "tournament_match_id" => tm.id })

        expect { described_class.new.perform(match.id) }
          .to raise_error(ActiveRecord::RecordNotFound)
      end
    end

    context "when match metadata is nil" do
      it "returns early without calling AdvancementEngine" do
        match = create(:match, :settled, game: game, winner: create(:user))
        match.update_columns(metadata: nil)

        expect(Tournaments::AdvancementEngine).not_to receive(:new)
        described_class.new.perform(match.id)
      end
    end

    context "when the tournament_match already has a winner" do
      it "returns early without calling AdvancementEngine" do
        data = build_settled_match_scenario
        data[:final].update!(winner_participant_id: data[:winner_participant].id)

        expect(Tournaments::AdvancementEngine).not_to receive(:new)
        described_class.new.perform(data[:match].id)
      end
    end
  end
end
