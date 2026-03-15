# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::MatchFactory do
  subject(:factory) { described_class.new(tournament_match: tournament_match) }

  let(:tournament) { create(:tournament, :in_progress) }
  let(:user1) { create(:user) }
  let(:user2) { create(:user) }
  let(:participant1) { create(:tournament_participant, tournament: tournament, user: user1, in_game_name: "PlayerOne") }
  let(:participant2) { create(:tournament_participant, tournament: tournament, user: user2, in_game_name: "PlayerTwo") }
  let(:tournament_match) do
    create(:tournament_match,
      tournament: tournament,
      player1_participant: participant1,
      player2_participant: participant2)
  end

  describe "#call" do
    context "when no match exists yet" do
      it "creates a Match record" do
        expect { factory.call }.to change(Match, :count).by(1)
      end

      it "sets the game from the tournament" do
        match = factory.call
        expect(match.game).to eq(tournament.game)
      end

      it "sets the token from the tournament" do
        match = factory.call
        expect(match.token).to eq(tournament.token)
      end

      it "sets the wager_amount_wei from the tournament entry fee" do
        match = factory.call
        expect(match.wager_amount_wei).to eq(tournament.entry_fee_wei)
      end

      it "sets the commission_rate from the tournament" do
        match = factory.call
        expect(match.commission_rate).to eq(tournament.commission_rate)
      end

      it "marks the match as private" do
        match = factory.call
        expect(match.private).to be(true)
      end

      it "generates a non-blank invite_code" do
        match = factory.call
        expect(match.invite_code).to be_present
      end

      it "embeds tournament_id in metadata" do
        match = factory.call
        expect(match.metadata["tournament_id"]).to eq(tournament.id)
      end

      it "embeds tournament_match_id in metadata" do
        match = factory.call
        expect(match.metadata["tournament_match_id"]).to eq(tournament_match.id)
      end

      it "embeds round number in metadata" do
        match = factory.call
        expect(match.metadata["round"]).to eq(tournament_match.round_number)
      end

      it "creates exactly 2 MatchPlayer records" do
        expect { factory.call }.to change(MatchPlayer, :count).by(2)
      end

      it "creates a creator MatchPlayer for participant1 with the correct in_game_name" do
        factory.call
        creator = MatchPlayer.find_by!(role: "creator")
        expect(creator.user).to eq(user1)
        expect(creator.in_game_name).to eq("PlayerOne")
      end

      it "creates a challenger MatchPlayer for participant2 with the correct in_game_name" do
        factory.call
        challenger = MatchPlayer.find_by!(role: "challenger")
        expect(challenger.user).to eq(user2)
        expect(challenger.in_game_name).to eq("PlayerTwo")
      end

      it "transitions the match to pending_deposits" do
        match = factory.call
        expect(match.status).to eq("pending_deposits")
      end

      it "stores the match_id on tournament_match" do
        match = factory.call
        expect(tournament_match.reload.match_id).to eq(match.id)
      end

      it "returns the created match" do
        result = factory.call
        expect(result).to be_a(Match)
      end

      it "generates a slug on the match" do
        match = factory.call
        expect(match.slug).to be_present
      end

      it "generates invite_code in 8-char alphanumeric format" do
        match = factory.call
        expect(match.invite_code).to match(/\A[A-Z0-9]{8}\z/)
      end

      it "returns a persisted match" do
        match = factory.call
        expect(match).to be_persisted
      end
    end

    context "when a match already exists (idempotency)" do
      let!(:existing_match) { create(:match, :pending_deposits) }
      let(:tournament_match) do
        create(:tournament_match,
          tournament: tournament,
          player1_participant: participant1,
          player2_participant: participant2,
          match: existing_match)
      end

      it "does not create a new Match" do
        expect { factory.call }.not_to change(Match, :count)
      end

      it "returns the existing match" do
        expect(factory.call).to eq(existing_match)
      end
    end
  end
end
