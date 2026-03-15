# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::Canceller do
  let!(:token) { create(:token) }
  let(:creator) { create(:user) }

  def call_service(tournament:, user:)
    described_class.new(tournament: tournament, user: user).call
  end

  describe "#call" do
    context "when the user is the creator" do
      it "cancels a draft tournament" do
        tournament = create(:tournament, creator: creator)
        call_service(tournament: tournament, user: creator)
        expect(tournament.reload).to be_cancelled
      end

      it "cancels a registration tournament" do
        tournament = create(:tournament, :registration, creator: creator)
        call_service(tournament: tournament, user: creator)
        expect(tournament.reload).to be_cancelled
      end

      it "cancels a locked tournament" do
        tournament = create(:tournament, :locked, creator: creator)
        call_service(tournament: tournament, user: creator)
        expect(tournament.reload).to be_cancelled
      end

      it "returns the cancelled tournament" do
        tournament = create(:tournament, creator: creator)
        result = call_service(tournament: tournament, user: creator)
        expect(result).to eq(tournament)
        expect(result).to be_cancelled
      end

      it "broadcasts lobby removal" do
        tournament = create(:tournament, :registration, creator: creator)
        expect(tournament).to receive(:broadcast_lobby_remove)
        call_service(tournament: tournament, user: creator)
      end
    end

    context "when the user is an admin" do
      let(:admin_address) { "0x" + "a" * 64 }
      let(:admin_user) { create(:user, starknet_address: admin_address) }

      before do
        allow(Rails.application.credentials).to receive(:dig).and_call_original
        allow(Rails.application.credentials).to receive(:dig)
          .with(:admin, :addresses)
          .and_return([ admin_address ])
      end

      it "cancels a tournament created by another user" do
        tournament = create(:tournament, :registration, creator: creator)
        call_service(tournament: tournament, user: admin_user)
        expect(tournament.reload).to be_cancelled
      end
    end

    context "when the user is neither creator nor admin" do
      it "raises BaseValidator::ValidationError" do
        tournament = create(:tournament, :registration, creator: creator)
        other_user = create(:user)

        expect {
          call_service(tournament: tournament, user: other_user)
        }.to raise_error(BaseValidator::ValidationError, /Only the creator can cancel/)
      end
    end

    context "when the tournament is in_progress" do
      it "raises BaseValidator::ValidationError" do
        tournament = create(:tournament, :in_progress, creator: creator)

        expect {
          call_service(tournament: tournament, user: creator)
        }.to raise_error(BaseValidator::ValidationError, /Cannot cancel a tournament that is already in progress/)
      end
    end

    context "when the tournament is completed" do
      it "raises BaseValidator::ValidationError" do
        tournament = create(:tournament, :completed, creator: creator)

        expect {
          call_service(tournament: tournament, user: creator)
        }.to raise_error(BaseValidator::ValidationError, /Cannot cancel a tournament that is already in progress/)
      end
    end

    context "when the tournament is already cancelled" do
      it "raises ValidationError because the status is not cancellable" do
        tournament = create(:tournament, creator: creator)
        tournament.cancel!

        expect {
          call_service(tournament: tournament, user: creator)
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "completed_at callback" do
      it "sets completed_at when cancelled" do
        tournament = create(:tournament, :registration, creator: creator)
        freeze_time do
          call_service(tournament: tournament, user: creator)
          expect(tournament.reload.completed_at).to be_within(1.second).of(Time.current)
        end
      end
    end

    context "when auth fails" do
      it "does not change the tournament status" do
        tournament = create(:tournament, :registration, creator: creator)
        other_user = create(:user)

        begin
          call_service(tournament: tournament, user: other_user)
        rescue BaseValidator::ValidationError
          nil
        end

        expect(tournament.reload).to be_registration
      end
    end
  end
end
