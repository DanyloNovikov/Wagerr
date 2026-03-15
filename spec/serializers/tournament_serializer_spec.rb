# frozen_string_literal: true

require "rails_helper"

RSpec.describe TournamentSerializer do
  let!(:token) { create(:token) }
  let(:game) { create(:game) }
  let(:creator_user) { create(:user, nickname: "Organizer") }

  let(:tournament) do
    create(:tournament, :registration,
           game: game,
           token: token,
           creator: creator_user,
           title: "Grand Prix",
           max_participants: 4,
           prize_pool_model: "per_match",
           entry_fee_wei: "500000000000000000")
  end

  describe "#as_json" do
    subject(:result) { described_class.new(tournament).as_json }

    it "includes all expected top-level keys" do
      expect(result.keys).to contain_exactly(
        :id, :slug, :title, :status, :prize_pool_model, :max_participants,
        :participants_count, :entry_fee_display, :entry_fee_wei,
        :commission_rate, :current_round, :total_rounds, :private,
        :invite_code, :game, :token, :creator, :winner,
        :started_at, :completed_at, :created_at
      )
    end

    it "serializes the id" do
      expect(result[:id]).to eq(tournament.id)
    end

    it "serializes the title" do
      expect(result[:title]).to eq("Grand Prix")
    end

    it "serializes the status" do
      expect(result[:status]).to eq("registration")
    end

    it "serializes the prize_pool_model" do
      expect(result[:prize_pool_model]).to eq("per_match")
    end

    it "serializes the max_participants" do
      expect(result[:max_participants]).to eq(4)
    end

    it "serializes participants_count" do
      expect(result[:participants_count]).to eq(0)
    end

    it "serializes entry_fee_wei" do
      expect(result[:entry_fee_wei]).to eq("500000000000000000")
    end

    it "serializes entry_fee_display" do
      expect(result[:entry_fee_display]).to be_a(String)
      expect(result[:entry_fee_display]).to include("STRK")
    end

    it "serializes commission_rate" do
      expect(result[:commission_rate]).to eq(3.5)
    end

    it "serializes private as false for a public tournament" do
      expect(result[:private]).to be false
    end

    it "serializes game with name and slug" do
      expect(result[:game]).to eq({ name: game.name, slug: game.slug })
    end

    it "serializes token as a nested token hash" do
      expect(result[:token]).to include(:id, :code, :symbol, :decimals)
    end

    it "serializes creator with id and display_name" do
      expect(result[:creator]).to eq({ id: creator_user.id, display_name: creator_user.display_name })
    end

    it "serializes winner as nil when no winner" do
      expect(result[:winner]).to be_nil
    end

    it "serializes winner with id and display_name when present" do
      winner = create(:user, nickname: "Champion")
      tournament.update!(winner: winner)
      fresh_result = described_class.new(tournament).as_json
      expect(fresh_result[:winner]).to eq({ id: winner.id, display_name: winner.display_name })
    end

    it "serializes slug" do
      expect(result[:slug]).to eq(tournament.slug)
    end

    it "serializes current_round" do
      expect(result[:current_round]).to eq(tournament.current_round)
    end

    it "serializes total_rounds" do
      expect(result[:total_rounds]).to eq(tournament.total_rounds)
    end

    it "serializes invite_code as nil for a public tournament" do
      expect(result[:invite_code]).to be_nil
    end

    context "with participants" do
      before { create_list(:tournament_participant, 2, tournament: tournament) }

      it "serializes participants_count as non-zero" do
        expect(described_class.new(tournament).as_json[:participants_count]).to eq(2)
      end
    end

    context "when started and completed" do
      let(:completed_tournament) do
        create(:tournament, :completed, game: game, token: token, creator: creator_user,
               started_at: 2.hours.ago, completed_at: 1.hour.ago)
      end

      it "serializes started_at" do
        result = described_class.new(completed_tournament).as_json
        expect(result[:started_at]).to be_present
      end

      it "serializes completed_at" do
        result = described_class.new(completed_tournament).as_json
        expect(result[:completed_at]).to be_present
      end
    end

    context "invite_code visibility" do
      let(:private_tournament) do
        create(:tournament, :registration, :private, game: game, token: token, creator: creator_user)
      end
      let(:participant_user) { create(:user) }

      before do
        create(:tournament_participant, tournament: private_tournament,
               user: participant_user, in_game_name: "Participant")
      end

      it "returns nil for invite_code when viewer is nil" do
        result = described_class.new(private_tournament).as_json
        expect(result[:invite_code]).to be_nil
      end

      it "returns nil for invite_code when viewer is not a participant or creator" do
        outsider = create(:user)
        result = described_class.new(private_tournament, viewer: outsider).as_json
        expect(result[:invite_code]).to be_nil
      end

      it "returns invite_code when viewer is the creator" do
        result = described_class.new(private_tournament, viewer: creator_user).as_json
        expect(result[:invite_code]).to eq(private_tournament.invite_code)
      end

      it "returns invite_code when viewer is a participant" do
        result = described_class.new(private_tournament, viewer: participant_user).as_json
        expect(result[:invite_code]).to eq(private_tournament.invite_code)
      end
    end

    context "when tournament has no token (edge case)" do
      it "serializes token as nil gracefully" do
        allow(tournament).to receive(:token).and_return(nil)
        result = described_class.new(tournament).as_json
        expect(result[:token]).to be_nil
      end
    end
  end

  describe "#as_json_with_bracket" do
    subject(:result) { described_class.new(tournament).as_json_with_bracket }

    let(:participant1) do
      create(:tournament_participant, tournament: tournament, seed: 1)
    end
    let(:participant2) do
      create(:tournament_participant, tournament: tournament, seed: 2)
    end
    let!(:tm) do
      create(:tournament_match, tournament: tournament, round_number: 1, slot_number: 1)
    end

    before { participant1; participant2 }


    it "includes all base keys plus participants and bracket" do
      expect(result).to include(:id, :title, :participants, :bracket)
    end

    it "serializes participants ordered by seed" do
      expect(result[:participants].map { |p| p[:seed] }).to eq([ 1, 2 ])
    end

    it "serializes bracket as an array of tournament match hashes" do
      expect(result[:bracket]).to be_an(Array)
      expect(result[:bracket].first).to include(:id, :round_number, :slot_number)
    end
  end

  describe ".many" do
    let(:tournament2) do
      create(:tournament, :registration, game: game, token: token, creator: creator_user,
             title: "Mini Cup", max_participants: 4)
    end

    it "returns an array of serialized hashes" do
      result = described_class.many([ tournament, tournament2 ])
      titles = result.map { |h| h[:title] }
      expect(titles).to contain_exactly("Grand Prix", "Mini Cup")
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end
end
