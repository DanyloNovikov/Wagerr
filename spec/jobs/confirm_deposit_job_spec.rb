# frozen_string_literal: true

require "rails_helper"

RSpec.describe ConfirmDepositJob, type: :job do
  let!(:token)          { create(:token) }
  let!(:chain)          { create(:chain, :active) }
  let(:game)            { create(:game) }
  let(:creator_user)    { create(:user) }
  let(:challenger_user) { create(:user) }

  let(:record) do
    create(:match, game: game, status: "pending_deposits").tap do |m|
      create(:match_player, match: m, user: creator_user,    role: "creator",
             in_game_name: "Magnus", deposited: false, deposit_tx_hash: "0xCREATOR")
      create(:match_player, match: m, user: challenger_user, role: "challenger",
             in_game_name: "Hikaru", deposited: false, deposit_tx_hash: "0xCHALLENGER")
    end
  end

  let(:tx_hash) { "0xabcdef1234567890" }
  let(:rpc_client) { instance_double(ApiClients::StarknetRpc) }

  before do
    allow(ApiClients::StarknetRpc).to receive(:new).and_return(rpc_client)
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove)  # rubocop:disable RSpec/AnyInstance
  end

  def creator_mp
    record.match_players.find_by(user: creator_user)
  end

  describe "retry configuration" do
    it "is configured to retry on StandardError" do
      rescues = described_class.rescue_handlers.map(&:first)
      expect(rescues).to include("StandardError")
    end
  end

  describe "when match_id does not exist" do
    it "raises ActiveRecord::RecordNotFound" do
      expect {
        described_class.new.perform(999_999, creator_user.id, tx_hash)
      }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "when user_id is not a player in the match" do
    it "raises ActiveRecord::RecordNotFound" do
      outsider = create(:user)
      expect {
        described_class.new.perform(record.id, outsider.id, tx_hash)
      }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "idempotency guard" do
    it "does nothing if the match_player is already deposited" do
      creator_mp.update!(deposited: true)
      expect(rpc_client).not_to receive(:get_transaction_status)
      described_class.new.perform(record.id, creator_user.id, tx_hash)
    end
  end

  let(:escrow_address) { "0x06b3c0ddd94263c33a9387e1fde62fe1dae01d962404e2d9c16ddf1fbbed8ed1" }
  let(:valid_receipt) { { "events" => [ { "from_address" => escrow_address } ] } }

  describe "ACCEPTED_ON_L2 with SUCCEEDED execution" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "SUCCEEDED" }
      )
      allow(rpc_client).to receive(:get_transaction_receipt).with(tx_hash).and_return(valid_receipt)
    end

    it "marks the match_player as deposited" do
      expect { described_class.new.perform(record.id, creator_user.id, tx_hash) }
        .to change { creator_mp.reload.deposited }.from(false).to(true)
    end

    it "does not enqueue AutoVerifyMatchJob when only one player has deposited" do
      expect {
        described_class.new.perform(record.id, creator_user.id, tx_hash)
      }.not_to have_enqueued_job(AutoVerifyMatchJob)
    end

    context "when the other player has already deposited (both_deposited?)" do
      before do
        record.match_players.find_by(user: challenger_user).update!(deposited: true)
      end

      it "calls confirm_funded! on the match" do
        expect { described_class.new.perform(record.id, creator_user.id, tx_hash) }
          .to change { record.reload.status }.from("pending_deposits").to("matched")
      end

      it "enqueues AutoVerifyMatchJob with a 5-minute wait" do
        expect {
          described_class.new.perform(record.id, creator_user.id, tx_hash)
        }.to have_enqueued_job(AutoVerifyMatchJob).with(record.id)
      end
    end
  end

  describe "ACCEPTED_ON_L1 with SUCCEEDED execution" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L1", "execution_status" => "SUCCEEDED" }
      )
      allow(rpc_client).to receive(:get_transaction_receipt).with(tx_hash).and_return(valid_receipt)
    end

    it "marks the match_player as deposited" do
      expect { described_class.new.perform(record.id, creator_user.id, tx_hash) }
        .to change { creator_mp.reload.deposited }.from(false).to(true)
    end
  end

  describe "ACCEPTED_ON_L2 with REVERTED execution" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "REVERTED" }
      )
    end

    it "clears deposit_tx_hash on the match_player" do
      creator_mp.update!(deposit_tx_hash: tx_hash)
      described_class.new.perform(record.id, creator_user.id, tx_hash)
      expect(creator_mp.reload.deposit_tx_hash).to be_nil
    end

    it "does not mark the match_player as deposited" do
      described_class.new.perform(record.id, creator_user.id, tx_hash)
      expect(creator_mp.reload.deposited).to be false
    end

    it "does not transition the match state" do
      expect { described_class.new.perform(record.id, creator_user.id, tx_hash) }
        .not_to change { record.reload.status }
    end
  end

  describe "REJECTED finality" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "REJECTED", "execution_status" => nil }
      )
    end

    it "clears deposit_tx_hash on the match_player" do
      creator_mp.update!(deposit_tx_hash: tx_hash)
      described_class.new.perform(record.id, creator_user.id, tx_hash)
      expect(creator_mp.reload.deposit_tx_hash).to be_nil
    end

    it "does not mark the match_player as deposited" do
      described_class.new.perform(record.id, creator_user.id, tx_hash)
      expect(creator_mp.reload.deposited).to be false
    end

    it "does not advance the match state" do
      expect { described_class.new.perform(record.id, creator_user.id, tx_hash) }
        .not_to change { record.reload.status }
    end
  end

  describe "still-pending transaction" do
    %w[RECEIVED NOT_RECEIVED].each do |pending_status|
      context "when finality_status is #{pending_status}" do
        before do
          allow(rpc_client).to receive(:get_transaction_status).and_return(
            { "finality_status" => pending_status, "execution_status" => nil }
          )
        end

        it "raises a TransactionPendingError so ActiveJob retries the job" do
          expect {
            described_class.new.perform(record.id, creator_user.id, tx_hash)
          }.to raise_error(ConfirmDepositJob::TransactionPendingError, /not yet finalized/)
        end

        it "does not modify the match_player" do
          expect {
            described_class.new.perform(record.id, creator_user.id, tx_hash) rescue nil
          }.not_to change { creator_mp.reload.deposited }
        end
      end
    end
  end

  describe "unknown finality_status" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "SOMETHING_NEW", "execution_status" => nil }
      )
    end

    it "raises a TransactionPendingError so ActiveJob retries" do
      expect {
        described_class.new.perform(record.id, creator_user.id, tx_hash)
      }.to raise_error(ConfirmDepositJob::TransactionPendingError, /not yet finalized/)
    end
  end

  describe "when RPC client raises an error" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_raise(Faraday::TimeoutError)
    end

    it "raises the error for ActiveJob retry" do
      expect {
        described_class.new.perform(record.id, creator_user.id, tx_hash)
      }.to raise_error(Faraday::TimeoutError)
    end

    it "does not modify the match_player" do
      expect {
        described_class.new.perform(record.id, creator_user.id, tx_hash) rescue nil
      }.not_to change { creator_mp.reload.deposited }
    end
  end

  describe "logging" do
    it "logs an error when execution is REVERTED" do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "REVERTED" }
      )
      expect(Rails.logger).to receive(:error).with(/reverted/)
      described_class.new.perform(record.id, creator_user.id, tx_hash)
    end

    it "logs an error when finality is REJECTED" do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "REJECTED", "execution_status" => nil }
      )
      expect(Rails.logger).to receive(:error).with(/rejected/)
      described_class.new.perform(record.id, creator_user.id, tx_hash)
    end
  end

  describe "AutoVerifyMatchJob scheduling" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "SUCCEEDED" }
      )
      allow(rpc_client).to receive(:get_transaction_receipt).with(tx_hash).and_return(valid_receipt)
      record.match_players.find_by(user: challenger_user).update!(deposited: true)
    end

    it "schedules AutoVerifyMatchJob with a 5-minute delay" do
      freeze_time do
        described_class.new.perform(record.id, creator_user.id, tx_hash)
        expect(AutoVerifyMatchJob).to have_been_enqueued
          .with(record.id)
          .at(5.minutes.from_now)
      end
    end
  end

  describe "broadcast_lobby_remove on REVERTED" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "REVERTED" }
      )
    end

    it "calls broadcast_lobby_remove" do
      expect_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
      described_class.new.perform(record.id, creator_user.id, tx_hash)
    end
  end

  describe "broadcast_lobby_prepend" do
    before do
      allow(rpc_client).to receive(:get_transaction_status).and_return(
        { "finality_status" => "ACCEPTED_ON_L2", "execution_status" => "SUCCEEDED" }
      )
      allow(rpc_client).to receive(:get_transaction_receipt).with(tx_hash).and_return(valid_receipt)
    end

    context "when the depositing player is the creator and match is waiting" do
      it "calls broadcast_lobby_prepend on the match" do
        record.update_columns(status: "waiting")
        expect_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
        described_class.new.perform(record.id, creator_user.id, tx_hash)
      end
    end

    context "when the depositing player is the challenger" do
      it "does not call broadcast_lobby_prepend" do
        expect_any_instance_of(Match).not_to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
        described_class.new.perform(record.id, challenger_user.id, tx_hash)
      end
    end
  end
end
