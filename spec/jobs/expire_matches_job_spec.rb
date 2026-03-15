# frozen_string_literal: true

require "rails_helper"

RSpec.describe ExpireMatchesJob, type: :job do
  # -------------------------------------------------------------------
  # Shared setup
  # -------------------------------------------------------------------
  let!(:token) { create(:token) }
  let(:game)   { create(:game) }

  # Silence Turbo broadcasts and refund job side-effects globally
  before do
    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
    allow(OracleRefundJob).to receive(:perform_later)
  end

  # -------------------------------------------------------------------
  # cancel_stale_waiting_matches — older than 2 hours
  # -------------------------------------------------------------------
  describe "cancel_stale_waiting_matches" do
    context "with a waiting match created more than 2 hours ago" do
      let!(:stale_match) do
        travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
      end

      it "transitions the match to cancelled" do
        expect { described_class.new.perform }
          .to change { stale_match.reload.status }.from("waiting").to("cancelled")
      end

      it "calls broadcast_lobby_remove on the match" do
        expect_any_instance_of(Match).to receive(:broadcast_lobby_remove).at_least(:once) # rubocop:disable RSpec/AnyInstance
        described_class.new.perform
      end
    end

    context "with a waiting match that has deposited players" do
      let!(:stale_match) do
        travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
      end

      before do
        create(:match_player, match: stale_match, user: create(:user),
               role: "creator", in_game_name: "Magnus", deposited: true)
      end

      it "enqueues OracleRefundJob for the stale match" do
        described_class.new.perform
        expect(OracleRefundJob).to have_received(:perform_later).with(stale_match.id)
      end
    end

    context "with a waiting match created less than 2 hours ago" do
      let!(:fresh_match) do
        travel_to(1.hour.ago) { create(:match, game: game, status: "waiting") }
      end

      it "does not cancel the fresh match" do
        expect { described_class.new.perform }
          .not_to change { fresh_match.reload.status }
      end
    end

    context "when a waiting match cannot be transitioned (AASM guard)" do
      it "continues processing remaining matches without raising" do
        # Two stale matches exist; both are picked up by the query.
        # Simulate a concurrent cancellation on the first match by making cancel! raise
        # AASM::InvalidTransition once, then proceeding normally for subsequent calls.
        stale1 = travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
        stale2 = travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }

        call_count = 0
        allow_any_instance_of(Match).to receive(:cancel!).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
          call_count += 1
          if call_count == 1
            raise AASM::InvalidTransition.new(stale1, :cancel, :default, [])
          else
            original.call(*args)
          end
        end

        expect { described_class.new.perform }.not_to raise_error
        # The second match should have been cancelled despite the first raising
        expect(stale2.reload.status).to eq("cancelled")
        # The first match was not cancelled because cancel! raised
        expect(stale1.reload.status).to eq("waiting")
      end
    end
  end

  # -------------------------------------------------------------------
  # cancel_stalled_deposit_matches — updated_at older than 30 minutes
  # -------------------------------------------------------------------
  describe "cancel_stalled_deposit_matches" do
    context "with a pending_deposits match stalled for over 30 minutes" do
      let!(:stalled_match) do
        travel_to(45.minutes.ago) do
          create(:match, game: game, status: "pending_deposits")
        end
      end

      it "transitions the match to cancelled" do
        expect { described_class.new.perform }
          .to change { stalled_match.reload.status }.from("pending_deposits").to("cancelled")
      end

      it "calls broadcast_lobby_remove on the stalled match" do
        expect_any_instance_of(Match).to receive(:broadcast_lobby_remove).at_least(:once) # rubocop:disable RSpec/AnyInstance
        described_class.new.perform
      end
    end

    context "with a pending_deposits match stalled for over 30 minutes and deposits made" do
      let!(:stalled_match) do
        travel_to(45.minutes.ago) do
          create(:match, game: game, status: "pending_deposits")
        end
      end

      before do
        create(:match_player, match: stalled_match, user: create(:user),
               role: "creator", in_game_name: "Magnus", deposited: true)
      end

      it "enqueues OracleRefundJob for the stalled match" do
        described_class.new.perform
        expect(OracleRefundJob).to have_received(:perform_later).with(stalled_match.id)
      end
    end

    context "with a pending_deposits match updated within the last 30 minutes" do
      let!(:active_match) do
        travel_to(10.minutes.ago) do
          create(:match, game: game, status: "pending_deposits")
        end
      end

      it "does not cancel the active deposit match" do
        expect { described_class.new.perform }
          .not_to change { active_match.reload.status }
      end
    end

    context "when a pending_deposits match cannot be transitioned (AASM guard)" do
      it "continues processing remaining matches without raising" do
        stalled1 = travel_to(45.minutes.ago) { create(:match, game: game, status: "pending_deposits") }
        stalled2 = travel_to(45.minutes.ago) { create(:match, game: game, status: "pending_deposits") }

        call_count = 0
        allow_any_instance_of(Match).to receive(:cancel!).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
          call_count += 1
          if call_count == 1
            raise AASM::InvalidTransition.new(stalled1, :cancel, :default, [])
          else
            original.call(*args)
          end
        end

        expect { described_class.new.perform }.not_to raise_error
        # The second match should have been cancelled despite the first raising
        expect(stalled2.reload.status).to eq("cancelled")
        # The first match was not cancelled because cancel! raised
        expect(stalled1.reload.status).to eq("pending_deposits")
      end
    end
  end

  # -------------------------------------------------------------------
  # Both phases run in a single #perform call
  # -------------------------------------------------------------------
  describe "combined execution" do
    let!(:stale_waiting) do
      travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
    end

    let!(:stalled_deposit) do
      travel_to(45.minutes.ago) { create(:match, game: game, status: "pending_deposits") }
    end

    it "cancels both the stale waiting match and the stalled deposit match" do
      described_class.new.perform
      expect(stale_waiting.reload.status).to eq("cancelled")
      expect(stalled_deposit.reload.status).to eq("cancelled")
    end

    it "does not affect unrelated matches in other states" do
      matched_match = create(:match, :matched, game: game)
      described_class.new.perform
      expect(matched_match.reload.status).to eq("matched")
    end
  end

  # -------------------------------------------------------------------
  # No matches to expire — safe no-op
  # -------------------------------------------------------------------
  describe "with no expired matches" do
    it "does not raise any errors" do
      expect { described_class.new.perform }.not_to raise_error
    end

    it "does not enqueue any OracleRefundJob" do
      described_class.new.perform
      expect(OracleRefundJob).not_to have_received(:perform_later)
    end
  end
end
