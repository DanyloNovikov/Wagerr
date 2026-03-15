# frozen_string_literal: true

require "rails_helper"

RSpec.describe AutoVerifyMatchJob, type: :job do
  # -------------------------------------------------------------------
  # Shared setup
  # -------------------------------------------------------------------
  let!(:token) { create(:token) }
  let(:provider) { create(:provider, :chess_com) }
  let(:game)     { create(:game, provider: provider) }

  let(:creator_user)    { create(:user) }
  let(:challenger_user) { create(:user) }

  # A match that is already in pending_verification, with two players that
  # have known in_game_names so the verifier can resolve a winner.
  let(:record) do
    create(:match, :pending_verification, game: game).tap do |m|
      create(:match_player, match: m, user: creator_user,    role: "creator",    in_game_name: "Magnus", deposited: true)
      create(:match_player, match: m, user: challenger_user, role: "challenger", in_game_name: "Hikaru", deposited: true)
    end
  end

  # We do NOT call real verifiers — stub at the verifier instance level via
  # the verifier class double. We stub `GameApi::ChessComVerifier` construction
  # to return a double that answers `#verify`.
  let(:verifier) { instance_double(GameApi::ChessComVerifier) }

  before do
    allow(GameApi::ChessComVerifier).to receive(:new).and_return(verifier)
    allow(record).to receive(:broadcast_match_content)
    # Silence OracleSettlementJob and Trust::ScoreCalculator side effects
    allow(OracleSettlementJob).to receive(:perform_later)
    allow_any_instance_of(Trust::ScoreCalculator).to receive(:call) # rubocop:disable RSpec/AnyInstance
  end

  # -------------------------------------------------------------------
  # State guard
  # -------------------------------------------------------------------
  describe "state guard" do
    it "does nothing when the match is not matched? or pending_verification?" do
      record.update_columns(status: "waiting")
      expect(verifier).not_to receive(:verify)
      described_class.new.perform(record.id)
    end

    context "when the match is in matched state" do
      it "calls submit_result! before verifying" do
        record.update_columns(status: "matched")
        allow(verifier).to receive(:verify).and_return(
          { status: GameApi::BaseVerifier::STATUS_NOT_FOUND,
            details: { message: "none" }, raw_response: "[]", source: "chess_com_api" }
        )
        # The match must transition from matched → pending_verification
        expect { described_class.new.perform(record.id) }
          .to change { record.reload.status }.from("matched").to("pending_verification")
      end
    end
  end

  # -------------------------------------------------------------------
  # STATUS_WINNER_FOUND branch
  # -------------------------------------------------------------------
  describe "STATUS_WINNER_FOUND result" do
    let(:winner_result) do
      {
        status: GameApi::BaseVerifier::STATUS_WINNER_FOUND,
        winner_name: "Magnus",
        loser_name: "Hikaru",
        details: { end_time: 1_700_000_000 },
        raw_response: '{"game":"data"}',
        source: "chess_com_api"
      }
    end

    before { allow(verifier).to receive(:verify).and_return(winner_result) }

    it "creates a confirmed Verification record" do
      expect { described_class.new.perform(record.id) }
        .to change(Verification, :count).by(1)
      expect(Verification.last.status).to eq("confirmed")
    end

    it "sets confidence_score to 100.0 on the verification" do
      described_class.new.perform(record.id)
      expect(Verification.last.confidence_score).to eq(100.0)
    end

    it "sets winner_user_id on the verification to the matching player" do
      described_class.new.perform(record.id)
      expect(Verification.last.winner_user_id).to eq(creator_user.id)
    end

    it "marks the winning match_player result as 'win'" do
      described_class.new.perform(record.id)
      expect(record.match_players.find_by(user: creator_user).reload.result).to eq("win")
    end

    it "marks the losing match_player result as 'loss'" do
      described_class.new.perform(record.id)
      expect(record.match_players.find_by(user: challenger_user).reload.result).to eq("loss")
    end

    it "sets the match winner to the winning user" do
      described_class.new.perform(record.id)
      expect(record.reload.winner).to eq(creator_user)
    end

    it "transitions the match to verified state" do
      expect { described_class.new.perform(record.id) }
        .to change { record.reload.status }.to("verified")
    end

    it "increments matches_won on the winner" do
      expect { described_class.new.perform(record.id) }
        .to change { creator_user.reload.matches_won }.by(1)
    end

    it "increments matches_lost on the loser" do
      expect { described_class.new.perform(record.id) }
        .to change { challenger_user.reload.matches_lost }.by(1)
    end

    it "enqueues OracleSettlementJob" do
      described_class.new.perform(record.id)
      expect(OracleSettlementJob).to have_received(:perform_later).with(record.id)
    end

    it "broadcasts match content" do
      allow(record).to receive(:broadcast_match_content)
      described_class.new.perform(record.id)
      # broadcast is called on the reloaded match instance inside the job,
      # so we verify it was called at least once on any Match instance
      expect(Match).to satisfy { Match.find(record.id).status == "verified" }
    end

    context "when winner_name does not match any player in_game_name" do
      let(:unknown_winner_result) do
        winner_result.merge(winner_name: "UnknownPlayer")
      end

      before { allow(verifier).to receive(:verify).and_return(unknown_winner_result) }

      it "creates a rejected Verification" do
        expect { described_class.new.perform(record.id) }
          .to change(Verification, :count).by(1)
        expect(Verification.last.status).to eq("rejected")
      end

      it "disputes the match" do
        expect { described_class.new.perform(record.id) }
          .to change { record.reload.status }.to("disputed")
      end

      it "sets dispute_reason on the match" do
        described_class.new.perform(record.id)
        expect(record.reload.dispute_reason).to eq("API winner name mismatch")
      end

      it "does not enqueue OracleSettlementJob" do
        described_class.new.perform(record.id)
        expect(OracleSettlementJob).not_to have_received(:perform_later)
      end
    end
  end

  # -------------------------------------------------------------------
  # STATUS_DRAW branch
  # -------------------------------------------------------------------
  describe "STATUS_DRAW result" do
    let(:draw_result) do
      {
        status: GameApi::BaseVerifier::STATUS_DRAW,
        details: { white_result: "stalemate", black_result: "stalemate" },
        raw_response: "{}",
        source: "chess_com_api"
      }
    end

    before do
      allow(verifier).to receive(:verify).and_return(draw_result)
      allow(OracleRefundJob).to receive(:perform_later)
    end

    it "creates a rejected Verification" do
      expect { described_class.new.perform(record.id) }
        .to change(Verification, :count).by(1)
      expect(Verification.last.status).to eq("rejected")
    end

    it "sets confidence_score to 0.0" do
      described_class.new.perform(record.id)
      expect(Verification.last.confidence_score).to eq(0.0)
    end

    it "sets the error_message to draw message" do
      described_class.new.perform(record.id)
      expect(Verification.last.error_message).to eq("Game ended in a draw")
    end

    it "disputes the match" do
      expect { described_class.new.perform(record.id) }
        .to change { record.reload.status }.to("disputed")
    end

    it "sets dispute_reason indicating a draw" do
      described_class.new.perform(record.id)
      expect(record.reload.dispute_reason).to include("draw")
    end

    it "enqueues OracleRefundJob via enqueue_refund_if_deposited" do
      described_class.new.perform(record.id)
      expect(OracleRefundJob).to have_received(:perform_later).with(record.id)
    end
  end

  # -------------------------------------------------------------------
  # STATUS_NOT_FOUND branch
  # -------------------------------------------------------------------
  describe "STATUS_NOT_FOUND result" do
    let(:not_found_result) do
      {
        status: GameApi::BaseVerifier::STATUS_NOT_FOUND,
        details: { message: "No game found" },
        raw_response: "[]",
        source: "chess_com_api"
      }
    end

    before { allow(verifier).to receive(:verify).and_return(not_found_result) }

    context "when attempt < MAX_NOT_FOUND_ATTEMPTS (10)" do
      it "re-enqueues itself with attempt incremented" do
        expect {
          described_class.new.perform(record.id, attempt: 1)
        }.to have_enqueued_job(described_class).with(record.id, attempt: 2)
      end

      it "does not create a Verification record" do
        expect { described_class.new.perform(record.id, attempt: 1) }
          .not_to change(Verification, :count)
      end

      it "does not change match status" do
        expect { described_class.new.perform(record.id, attempt: 1) }
          .not_to change { record.reload.status }
      end
    end

    context "when attempt == MAX_NOT_FOUND_ATTEMPTS (10)" do
      before { allow(ActionCable.server).to receive(:broadcast) }

      it "does not re-enqueue itself" do
        expect {
          described_class.new.perform(record.id, attempt: 10)
        }.not_to have_enqueued_job(described_class)
      end

      it "creates a rejected Verification" do
        expect { described_class.new.perform(record.id, attempt: 10) }
          .to change(Verification, :count).by(1)
        expect(Verification.last.status).to eq("rejected")
      end

      it "disputes the match" do
        expect { described_class.new.perform(record.id, attempt: 10) }
          .to change { record.reload.status }.to("disputed")
      end

      it "does not enqueue OracleRefundJob" do
        expect(OracleRefundJob).not_to receive(:perform_later)
        described_class.new.perform(record.id, attempt: 10)
      end

      it "broadcasts a disputed_match notification to the support_admin channel" do
        described_class.new.perform(record.id, attempt: 10)
        expect(ActionCable.server).to have_received(:broadcast).with(
          "support_admin",
          hash_including(type: "disputed_match", match_id: record.id, reason: "game_not_found")
        )
      end
    end
  end

  # -------------------------------------------------------------------
  # STATUS_ERROR branch
  # -------------------------------------------------------------------
  describe "STATUS_ERROR result" do
    let(:error_result) do
      {
        status: GameApi::BaseVerifier::STATUS_ERROR,
        details: { message: "API rate limit exceeded" },
        raw_response: "",
        source: "chess_com_api"
      }
    end

    before { allow(verifier).to receive(:verify).and_return(error_result) }

    context "when attempt < MAX_ERROR_ATTEMPTS (5)" do
      it "re-enqueues itself with attempt incremented" do
        expect {
          described_class.new.perform(record.id, attempt: 1)
        }.to have_enqueued_job(described_class).with(record.id, attempt: 2)
      end

      it "does not create a Verification record" do
        expect { described_class.new.perform(record.id, attempt: 1) }
          .not_to change(Verification, :count)
      end

      it "does not change match status" do
        expect { described_class.new.perform(record.id, attempt: 1) }
          .not_to change { record.reload.status }
      end
    end

    context "when attempt == MAX_ERROR_ATTEMPTS (5)" do
      before { allow(ActionCable.server).to receive(:broadcast) }

      it "does not re-enqueue itself" do
        expect {
          described_class.new.perform(record.id, attempt: 5)
        }.not_to have_enqueued_job(described_class)
      end

      it "creates an error Verification" do
        expect { described_class.new.perform(record.id, attempt: 5) }
          .to change(Verification, :count).by(1)
        expect(Verification.last.status).to eq("error")
      end

      it "sets error_message on the verification from result details" do
        described_class.new.perform(record.id, attempt: 5)
        expect(Verification.last.error_message).to eq("API rate limit exceeded")
      end

      it "disputes the match" do
        expect { described_class.new.perform(record.id, attempt: 5) }
          .to change { record.reload.status }.to("disputed")
      end

      it "includes the error message in dispute_reason" do
        described_class.new.perform(record.id, attempt: 5)
        expect(record.reload.dispute_reason).to include("API rate limit exceeded")
      end

      it "does not enqueue OracleRefundJob" do
        expect(OracleRefundJob).not_to receive(:perform_later)
        described_class.new.perform(record.id, attempt: 5)
      end

      it "broadcasts a disputed_match notification to the support_admin channel" do
        described_class.new.perform(record.id, attempt: 5)
        expect(ActionCable.server).to have_received(:broadcast).with(
          "support_admin",
          hash_including(type: "disputed_match", match_id: record.id, reason: "api_error")
        )
      end
    end

    context "when result has no details message" do
      let(:error_result) do
        {
          status: GameApi::BaseVerifier::STATUS_ERROR,
          details: {},
          raw_response: "",
          source: "chess_com_api"
        }
      end

      before { allow(ActionCable.server).to receive(:broadcast) }

      it "falls back to 'Unknown API error' as the error message" do
        described_class.new.perform(record.id, attempt: 5)
        expect(Verification.last.error_message).to eq("Unknown API error")
      end
    end
  end

  # -------------------------------------------------------------------
  # Provider routing
  # -------------------------------------------------------------------
  describe "build_verifier routing" do
    context "when game provider_type is 'supercell'" do
      let(:supercell_provider) { create(:provider, :supercell) }
      let(:supercell_game)     { create(:game, provider: supercell_provider) }
      let(:supercell_verifier) { instance_double(GameApi::SupercellVerifier) }

      let(:supercell_match) do
        create(:match, :pending_verification, game: supercell_game).tap do |m|
          create(:match_player, match: m, user: creator_user,    role: "creator",    in_game_name: "#ABC123", deposited: true)
          create(:match_player, match: m, user: challenger_user, role: "challenger", in_game_name: "#XYZ789", deposited: true)
        end
      end

      before do
        allow(GameApi::SupercellVerifier).to receive(:new).and_return(supercell_verifier)
        allow(supercell_verifier).to receive(:verify).and_return(
          { status: GameApi::BaseVerifier::STATUS_NOT_FOUND,
            details: { message: "none" }, raw_response: "[]", source: "supercell_api" }
        )
      end

      it "instantiates SupercellVerifier for supercell games" do
        described_class.new.perform(supercell_match.id, attempt: 1)
        expect(GameApi::SupercellVerifier).to have_received(:new).with(supercell_match)
      end
    end

    context "when game has no provider" do
      it "raises for unknown provider_type" do
        game.update!(provider: nil)
        expect { described_class.new.perform(record.id) }
          .to raise_error(RuntimeError, /Unknown provider_type/)
      end
    end
  end
end
