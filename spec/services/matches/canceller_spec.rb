# frozen_string_literal: true

require "rails_helper"

RSpec.describe Matches::Canceller do
  let(:creator) { create(:user) }
  let(:other_user) { create(:user) }
  let(:game) { create(:game) }
  let!(:token) { create(:token) }

  let(:the_match) do
    m = create(:match, game: game, token: token, status: "waiting")
    create(:match_player, match: m, user: creator, role: "creator", deposited: true)
    m
  end

  def canceller(user: creator, match: the_match)
    described_class.new(user: user, match: match)
  end

  describe "#call" do
    context "when the creator cancels a waiting match" do
      it "transitions the match to cancelled" do
        canceller.call
        expect(the_match.reload).to be_cancelled
      end

      it "sets completed_at via the AASM after callback" do
        freeze_time do
          canceller.call
          expect(the_match.reload.completed_at).to be_within(1.second).of(Time.current)
        end
      end

      it "returns the match" do
        result = canceller.call
        expect(result).to eq(the_match)
      end

      it "broadcasts lobby_remove because match was waiting" do
        expect(the_match).to receive(:broadcast_lobby_remove)
        canceller.call
      end

      it "broadcasts match content update" do
        expect(the_match).to receive(:broadcast_match_content)
        canceller.call
      end
    end

    context "when the creator cancels a pending_deposits match" do
      let(:the_match) do
        m = create(:match, game: game, token: token, status: "pending_deposits")
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "transitions to cancelled" do
        canceller.call
        expect(the_match.reload).to be_cancelled
      end

      it "does NOT broadcast lobby_remove (was not waiting)" do
        expect(the_match).not_to receive(:broadcast_lobby_remove)
        canceller.call
      end
    end

    context "when a non-creator tries to cancel" do
      it "raises ValidationError with the correct message" do
        expect { canceller(user: other_user).call }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Only the creator can cancel")
          end
      end

      it "does not change the match status" do
        begin
          canceller(user: other_user).call
        rescue BaseValidator::ValidationError
          nil
        end
        expect(the_match.reload).to be_waiting
      end
    end

    context "when the match is in progress (matched)" do
      let(:the_match) do
        m = create(:match, :matched, game: game, token: token)
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises ValidationError with the correct message" do
        expect { canceller.call }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Cannot cancel a match in progress")
          end
      end
    end

    context "when the match is in pending_verification state" do
      let(:the_match) do
        m = create(:match, :pending_verification, game: game, token: token)
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises ValidationError" do
        expect { canceller.call }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Cannot cancel a match in progress")
          end
      end
    end

    context "when the match is verified" do
      let(:the_match) do
        m = create(:match, game: game, token: token, status: "verified")
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "raises ValidationError" do
        expect { canceller.call }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to eq("Cannot cancel a match in progress")
          end
      end
    end

    context "consecutive cancel limit" do
      before do
        Matches::Canceller::MAX_CONSECUTIVE_CANCELS.times do
          prior = create(:match, game: game, token: token, status: "cancelled",
                         created_at: 1.hour.ago)
          create(:match_player, match: prior, user: creator, role: "creator")
        end
      end

      it "raises ValidationError when the consecutive cancel limit is reached" do
        expect { canceller.call }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:general]).to include("cancelled 3 matches in a row")
          end
      end

      it "does not transition the match" do
        begin
          canceller.call
        rescue BaseValidator::ValidationError
          nil
        end
        expect(the_match.reload).to be_waiting
      end

      context "when one of the prior matches is not cancelled" do
        it "allows the cancel when the streak is broken" do
          prior_settled = create(:match, game: game, token: token, status: "settled",
                                 created_at: 2.hours.ago)
          create(:match_player, match: prior_settled, user: creator, role: "creator")

          creator.matches.where(status: "cancelled").order(created_at: :desc).last
            .update!(status: "settled")

          expect { canceller.call }.not_to raise_error
        end
      end
    end

    context "refund enqueueing" do
      context "when a deposit exists" do
        it "enqueues OracleRefundJob" do
          expect { canceller.call }.to have_enqueued_job(OracleRefundJob).with(the_match.id)
        end
      end

      context "when no deposit exists" do
        let(:the_match) do
          m = create(:match, game: game, token: token, status: "waiting")
          create(:match_player, match: m, user: creator, role: "creator", deposited: false)
          m
        end

        it "does not enqueue OracleRefundJob" do
          expect { canceller.call }.not_to have_enqueued_job(OracleRefundJob)
        end
      end
    end

    context "when the match is disputed" do
      let(:the_match) do
        m = create(:match, game: game, token: token, status: "disputed")
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      it "transitions to cancelled (disputed is a valid source state)" do
        canceller.call
        expect(the_match.reload).to be_cancelled
      end
    end

    context "when the match is already cancelled" do
      let(:the_match) do
        m = create(:match, game: game, token: token, status: "cancelled")
        create(:match_player, match: m, user: creator, role: "creator")
        m
      end

      it "raises AASM::InvalidTransition" do
        expect { canceller.call }.to raise_error(AASM::InvalidTransition)
      end
    end

    context "when the match is settled" do
      let(:the_match) do
        m = create(:match, game: game, token: token, status: "settled")
        create(:match_player, match: m, user: creator, role: "creator")
        m
      end

      it "raises AASM::InvalidTransition" do
        expect { canceller.call }.to raise_error(AASM::InvalidTransition)
      end
    end
  end

  describe "MAX_CONSECUTIVE_CANCELS" do
    it "equals 3" do
      expect(described_class::MAX_CONSECUTIVE_CANCELS).to eq(3)
    end
  end
end
