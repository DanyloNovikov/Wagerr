# frozen_string_literal: true

require "rails_helper"

RSpec.describe ExpireMatchesJob, type: :job do
  let!(:token) { create(:token) }
  let(:game)   { create(:game) }

  before do
    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
    allow(OracleRefundJob).to receive(:perform_later)
  end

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

    context "with a waiting match created just under 2 hours ago" do
      let!(:boundary_match) do
        travel_to(119.minutes.ago) { create(:match, game: game, status: "waiting") }
      end

      it "does not cancel the boundary match" do
        expect { described_class.new.perform }
          .not_to change { boundary_match.reload.status }
      end
    end

    context "with a waiting match without deposited players" do
      let!(:stale_match) do
        travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
      end

      it "does not enqueue OracleRefundJob" do
        described_class.new.perform
        expect(OracleRefundJob).not_to have_received(:perform_later)
      end
    end

    context "with multiple stale waiting matches" do
      let!(:stale1) { travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") } }
      let!(:stale2) { travel_to(4.hours.ago) { create(:match, game: game, status: "waiting") } }

      it "cancels all of them" do
        described_class.new.perform
        expect(stale1.reload.status).to eq("cancelled")
        expect(stale2.reload.status).to eq("cancelled")
      end
    end

    it "sets completed_at on cancelled matches" do
      stale = travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
      described_class.new.perform
      expect(stale.reload.completed_at).to be_present
    end

    it "logs a warning when AASM::InvalidTransition is raised" do
      stale = travel_to(3.hours.ago) { create(:match, game: game, status: "waiting") }
      allow_any_instance_of(Match).to receive(:cancel!).and_raise(AASM::InvalidTransition.new(stale, :cancel, :default, [])) # rubocop:disable RSpec/AnyInstance
      expect(Rails.logger).to receive(:warn).with(/Could not cancel stale match/)
      described_class.new.perform
    end

    context "when a waiting match cannot be transitioned (AASM guard)" do
      it "continues processing remaining matches without raising" do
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
        expect(stale2.reload.status).to eq("cancelled")
        expect(stale1.reload.status).to eq("waiting")
      end
    end
  end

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

    context "with a pending_deposits match updated just under 30 minutes ago" do
      let!(:boundary_match) do
        travel_to(29.minutes.ago) do
          create(:match, game: game, status: "pending_deposits")
        end
      end

      it "does not cancel the boundary match" do
        expect { described_class.new.perform }
          .not_to change { boundary_match.reload.status }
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
        expect(stalled2.reload.status).to eq("cancelled")
        expect(stalled1.reload.status).to eq("pending_deposits")
      end
    end
  end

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
