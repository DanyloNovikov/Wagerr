# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentMatchSerializer do
  subject(:serializer) { described_class.new(tournament_match) }

  let(:tournament) { create(:tournament, :registration) }

  let(:user1) { create(:user, nickname: "P1") }
  let(:user2) { create(:user, nickname: "P2") }

  let(:participant1) do
    create(:tournament_participant, tournament: tournament, user: user1,
           in_game_name: "P1#IGN", seed: 1)
  end
  let(:participant2) do
    create(:tournament_participant, tournament: tournament, user: user2,
           in_game_name: "P2#IGN", seed: 2)
  end

  let(:tournament_match) do
    create(:tournament_match,
           tournament: tournament,
           round_number: 1,
           slot_number: 1,
           player1_participant: participant1,
           player2_participant: participant2,
           bye: false)
  end


  describe "#as_json" do
    subject(:result) { serializer.as_json }

    it "includes all expected keys" do
      expect(result.keys).to contain_exactly(
        :id, :round_number, :slot_number, :player1, :player2,
        :winner, :bye, :match_id, :match_status, :next_match_id
      )
    end

    it "serializes the id" do
      expect(result[:id]).to eq(tournament_match.id)
    end

    it "serializes the round_number" do
      expect(result[:round_number]).to eq(1)
    end

    it "serializes the slot_number" do
      expect(result[:slot_number]).to eq(1)
    end

    it "serializes bye as false" do
      expect(result[:bye]).to be false
    end

    it "serializes match_id as nil when no linked match" do
      expect(result[:match_id]).to be_nil
    end

    it "serializes match_status as nil when no linked match" do
      expect(result[:match_status]).to be_nil
    end

    it "serializes next_match_id as nil when no next match" do
      expect(result[:next_match_id]).to be_nil
    end

    describe "player1 serialization" do
      it "includes id, in_game_name, and nested user" do
        expect(result[:player1]).to include(:id, :in_game_name, :user)
      end

      it "serializes the correct in_game_name for player1" do
        expect(result[:player1][:in_game_name]).to eq("P1#IGN")
      end

      it "serializes the user display_name for player1" do
        expect(result[:player1][:user][:display_name]).to eq(user1.display_name)
      end
    end

    describe "player2 serialization" do
      it "includes id, in_game_name, and nested user" do
        expect(result[:player2]).to include(:id, :in_game_name, :user)
      end

      it "serializes the correct in_game_name for player2" do
        expect(result[:player2][:in_game_name]).to eq("P2#IGN")
      end
    end

    describe "winner serialization" do
      it "returns nil when no winner is set" do
        expect(result[:winner]).to be_nil
      end

      it "serializes the winner when set" do
        tournament_match.update!(winner_participant: participant1)
        result = serializer.as_json
        expect(result[:winner][:id]).to eq(participant1.id)
        expect(result[:winner][:in_game_name]).to eq("P1#IGN")
      end
    end

    context "when player slots are empty (future round placeholder)" do
      let(:tournament_match) do
        create(:tournament_match,
               tournament: tournament,
               round_number: 2,
               slot_number: 1)
      end

      it "serializes player1 as nil" do
        expect(result[:player1]).to be_nil
      end

      it "serializes player2 as nil" do
        expect(result[:player2]).to be_nil
      end
    end

    context "when linked to a real match" do
      let!(:token) { create(:token) }
      let(:real_match) { create(:match, :matched, game: tournament.game, token: token) }

      before { tournament_match.update!(match: real_match) }

      it "serializes match_id" do
        expect(result[:match_id]).to eq(real_match.id)
      end

      it "serializes match_status" do
        expect(result[:match_status]).to eq("matched")
      end
    end

    context "with a bye match" do
      let(:tournament_match) do
        create(:tournament_match,
               tournament: tournament,
               round_number: 1,
               slot_number: 2,
               player1_participant: participant1,
               bye: true)
      end

      it "serializes bye as true" do
        expect(result[:bye]).to be true
      end
    end
  end

  describe ".many" do
    let(:tournament_match2) do
      create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 2)
    end

    it "returns an array of serialized hashes" do
      result = described_class.many([ tournament_match, tournament_match2 ])
      expect(result.size).to eq(2)
      expect(result.map { |h| h[:slot_number] }).to contain_exactly(1, 2)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "next_match_id when set" do
    let(:final_match) do
      create(:tournament_match, tournament: tournament, round_number: 2, slot_number: 1)
    end

    let(:semi) do
      create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1,
             player1_participant: participant1, player2_participant: participant2,
             next_match: final_match)
    end

    it "serializes the next_match_id" do
      result = described_class.new(semi).as_json
      expect(result[:next_match_id]).to eq(final_match.id)
    end
  end

  describe "player user id" do
    it "includes user.id in player1" do
      result = serializer.as_json
      expect(result[:player1][:user][:id]).to eq(user1.id)
    end

    it "includes user.id in player2" do
      result = serializer.as_json
      expect(result[:player2][:user][:id]).to eq(user2.id)
    end
  end
end
