# frozen_string_literal: true

require "rails_helper"

RSpec.describe OracleSettlementJob, type: :job do
  let!(:token)       { create(:token) }
  let(:game)         { create(:game) }
  let(:winner_user)  { create(:user) }
  let(:loser_user)   { create(:user) }

  let(:record) do
    create(:match, game: game, status: "verified", winner: winner_user).tap do |m|
      create(:match_player, match: m, user: winner_user, role: "creator",    in_game_name: "Magnus", deposited: true)
      create(:match_player, match: m, user: loser_user,  role: "challenger", in_game_name: "Hikaru", deposited: true)
    end
  end

  let(:sender) { instance_double(Starknet::TransactionSender) }
  let(:returned_tx_hash) { "0xdeadbeefdeadbeef" }

  before do
    allow(Starknet::TransactionSender).to receive(:new).and_return(sender)
    allow(sender).to receive(:settle_match).and_return(returned_tx_hash)
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
  end

  describe "when match_id does not exist" do
    it "raises ActiveRecord::RecordNotFound" do
      expect { described_class.new.perform(999_999) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "retry configuration" do
    it "retries on TransactionError" do
      rescues = described_class.rescue_handlers.map(&:first)
      expect(rescues).to include("Starknet::TransactionSender::TransactionError")
    end

    it "retries on StandardError" do
      rescues = described_class.rescue_handlers.map(&:first)
      expect(rescues).to include("StandardError")
    end
  end

  describe "happy path" do
    it "creates an OracleTransaction with action settle_winner and status pending" do
      oracle_tx = nil
      allow(OracleTransaction).to receive(:create!).and_wrap_original do |m, **attrs|
        oracle_tx = m.call(**attrs)
        oracle_tx
      end

      described_class.new.perform(record.id)
      expect(oracle_tx.action).to eq("settle_winner")
    end

    it "calls TransactionSender#settle_match with correct arguments" do
      described_class.new.perform(record.id)
      expect(sender).to have_received(:settle_match).with(
        match_id: record.contract_match_id.to_i,
        winner_address: winner_user.starknet_address
      )
    end

    it "updates the OracleTransaction to confirmed with the tx_hash" do
      described_class.new.perform(record.id)
      oracle_tx = OracleTransaction.last
      expect(oracle_tx.status).to eq("confirmed")
      expect(oracle_tx.tx_hash).to eq(returned_tx_hash)
    end

    it "stores the tx_hash on the match" do
      described_class.new.perform(record.id)
      expect(record.reload.chain_tx_hash).to eq(returned_tx_hash)
    end

    it "transitions the match to settled" do
      expect { described_class.new.perform(record.id) }
        .to change { record.reload.status }.from("verified").to("settled")
    end

    it "stores the winner address in the OracleTransaction payload" do
      described_class.new.perform(record.id)
      expect(OracleTransaction.last.payload).to include("winner" => winner_user.starknet_address)
    end

    it "sets completed_at on the match" do
      described_class.new.perform(record.id)
      expect(record.reload.completed_at).to be_present
    end

    it "broadcasts match content" do
      expect_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
      described_class.new.perform(record.id)
    end

    it "links the OracleTransaction to the most recent Verification" do
      verification = create(:verification, :confirmed, match: record, winner_user: winner_user)
      described_class.new.perform(record.id)
      oracle_tx = OracleTransaction.last
      expect(oracle_tx.verification).to eq(verification)
    end
  end

  describe "state guards" do
    %w[waiting pending_deposits matched pending_verification settled cancelled disputed].each do |bad_status|
      context "when match status is #{bad_status}" do
        it "does nothing" do
          record.update_columns(status: bad_status)
          expect(Starknet::TransactionSender).not_to receive(:new)
          described_class.new.perform(record.id)
        end
      end
    end

    context "when match has no winner" do
      it "does nothing" do
        record.update!(winner: nil)
        expect(Starknet::TransactionSender).not_to receive(:new)
        described_class.new.perform(record.id)
      end
    end
  end

  describe "idempotency guard" do
    context "when a pending OracleTransaction already exists" do
      before do
        OracleTransaction.create!(
          match: record,
          action: "settle_winner",
          status: "pending",
          payload: {}
        )
      end

      it "does not create another OracleTransaction" do
        expect { described_class.new.perform(record.id) }
          .not_to change(OracleTransaction, :count)
      end

      it "does not call TransactionSender" do
        expect(Starknet::TransactionSender).not_to receive(:new)
        described_class.new.perform(record.id)
      end
    end

    context "when a confirmed OracleTransaction already exists" do
      before do
        OracleTransaction.create!(
          match: record,
          action: "settle_winner",
          status: "confirmed",
          tx_hash: "0xalreadydone",
          payload: {}
        )
      end

      it "does not call TransactionSender" do
        expect(Starknet::TransactionSender).not_to receive(:new)
        described_class.new.perform(record.id)
      end
    end
  end

  describe "TransactionSender::TransactionError handling" do
    before do
      allow(sender).to receive(:settle_match)
        .and_raise(Starknet::TransactionSender::TransactionError, "starkli invoke failed: timeout")
    end

    it "marks the OracleTransaction as failed" do
      described_class.new.perform(record.id) rescue nil
      expect(OracleTransaction.last.status).to eq("failed")
    end

    it "stores the error message on the OracleTransaction" do
      described_class.new.perform(record.id) rescue nil
      expect(OracleTransaction.last.error_message).to include("starkli invoke failed")
    end

    it "re-raises the error so ActiveJob can retry" do
      expect { described_class.new.perform(record.id) }
        .to raise_error(Starknet::TransactionSender::TransactionError)
    end

    it "does not transition the match to settled" do
      described_class.new.perform(record.id) rescue nil
      expect(record.reload.status).to eq("verified")
    end
  end

  describe "ApiClients::StarknetRpc::RpcError handling" do
    before do
      allow(sender).to receive(:settle_match)
        .and_raise(ApiClients::StarknetRpc::RpcError, "RPC connection refused")
    end

    it "marks the OracleTransaction as failed" do
      described_class.new.perform(record.id) rescue nil
      expect(OracleTransaction.last.status).to eq("failed")
    end

    it "re-raises the error so ActiveJob can retry" do
      expect { described_class.new.perform(record.id) }
        .to raise_error(ApiClients::StarknetRpc::RpcError)
    end
  end

  describe "TournamentAdvancementJob enqueueing" do
    context "when match has a tournament_match_id in metadata" do
      before do
        record.update!(metadata: { "tournament_match_id" => 42 })
      end

      it "enqueues TournamentAdvancementJob after settlement" do
        expect { described_class.new.perform(record.id) }
          .to have_enqueued_job(TournamentAdvancementJob).with(record.id)
      end
    end

    context "when match has no tournament_match_id in metadata" do
      before { record.update!(metadata: {}) }

      it "does not enqueue TournamentAdvancementJob" do
        expect { described_class.new.perform(record.id) }
          .not_to have_enqueued_job(TournamentAdvancementJob)
      end
    end

    context "when match metadata is nil" do
      before { record.update_columns(metadata: nil) }

      it "does not enqueue TournamentAdvancementJob" do
        expect { described_class.new.perform(record.id) }
          .not_to have_enqueued_job(TournamentAdvancementJob)
      end
    end
  end
end
