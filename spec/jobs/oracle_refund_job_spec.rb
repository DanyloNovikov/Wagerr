# frozen_string_literal: true

require "rails_helper"

RSpec.describe OracleRefundJob, type: :job do
  let!(:token)       { create(:token) }
  let(:sender) { instance_double(Starknet::TransactionSender) }
  let(:returned_tx_hash) { "0xrefundtxhash" }
  let(:game)         { create(:game) }
  let(:creator_user) { create(:user) }

  def match_in_state(aasm_status)
    create(:match, game: game, status: aasm_status).tap do |m|
      create(:match_player, match: m, user: creator_user, role: "creator",
             in_game_name: "Magnus", deposited: true)
    end
  end


  before do
    allow(Starknet::TransactionSender).to receive(:new).and_return(sender)
    allow(sender).to receive(:refund_match).and_return(returned_tx_hash)
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
  end

  describe "when match_id does not exist" do
    it "raises ActiveRecord::RecordNotFound" do
      expect { described_class.new.perform(999_999) }
        .to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  describe "retry configuration" do
    it "retries on StandardError" do
      rescues = described_class.rescue_handlers.map(&:first)
      expect(rescues).to include("StandardError")
    end
  end

  describe "happy path with a cancelled match" do
    let(:record) { match_in_state("cancelled") }

    it "creates an OracleTransaction with action refund and status pending" do
      expect { described_class.new.perform(record.id) }
        .to change(OracleTransaction, :count).by(1)
      expect(OracleTransaction.last.action).to eq("refund")
    end

    it "calls TransactionSender#refund_match with the contract_match_id and player addresses" do
      described_class.new.perform(record.id)
      expect(sender).to have_received(:refund_match).with(
        match_id: record.contract_match_id.to_i,
        player_addresses: [ creator_user.starknet_address ]
      )
    end

    it "updates the OracleTransaction to confirmed with the tx_hash" do
      described_class.new.perform(record.id)
      oracle_tx = OracleTransaction.last
      expect(oracle_tx.status).to eq("confirmed")
      expect(oracle_tx.tx_hash).to eq(returned_tx_hash)
    end

    it "stores the correct payload on the OracleTransaction" do
      described_class.new.perform(record.id)
      expect(OracleTransaction.last.payload).to eq({ "match_id" => record.contract_match_id })
    end
  end

  describe "happy path with a disputed match" do
    let(:record) { match_in_state("disputed") }

    it "creates an OracleTransaction and calls the refund" do
      described_class.new.perform(record.id)
      expect(sender).to have_received(:refund_match)
    end

    it "updates OracleTransaction to confirmed" do
      described_class.new.perform(record.id)
      expect(OracleTransaction.last.status).to eq("confirmed")
    end
  end

  describe "player addresses" do
    context "with multiple deposited players" do
      let(:challenger_user) { create(:user) }
      let(:record) do
        create(:match, game: game, status: "cancelled").tap do |m|
          create(:match_player, match: m, user: creator_user, role: "creator",
                 in_game_name: "Magnus", deposited: true)
          create(:match_player, match: m, user: challenger_user, role: "challenger",
                 in_game_name: "Hikaru", deposited: true)
        end
      end

      it "passes all deposited player addresses to refund_match" do
        described_class.new.perform(record.id)
        expect(sender).to have_received(:refund_match).with(
          match_id: record.contract_match_id.to_i,
          player_addresses: contain_exactly(creator_user.starknet_address, challenger_user.starknet_address)
        )
      end
    end

    context "when only one player deposited" do
      let(:record) do
        create(:match, game: game, status: "cancelled").tap do |m|
          create(:match_player, match: m, user: creator_user, role: "creator",
                 in_game_name: "Magnus", deposited: true)
          create(:match_player, match: m, user: create(:user), role: "challenger",
                 in_game_name: "Hikaru", deposited: false)
        end
      end

      it "passes only the deposited player address" do
        described_class.new.perform(record.id)
        expect(sender).to have_received(:refund_match).with(
          match_id: record.contract_match_id.to_i,
          player_addresses: [ creator_user.starknet_address ]
        )
      end
    end
  end

  describe "broadcast" do
    let(:record) { match_in_state("cancelled") }

    it "calls broadcast_match_content after refund" do
      expect_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
      described_class.new.perform(record.id)
    end
  end

  describe "state guard" do
    %w[waiting pending_deposits matched pending_verification verified settled].each do |bad_status|
      context "when match status is #{bad_status}" do
        it "does nothing" do
          record = create(:match, game: game, status: bad_status)
          expect(Starknet::TransactionSender).not_to receive(:new)
          described_class.new.perform(record.id)
        end
      end
    end
  end

  describe "Starknet::TransactionSender::TransactionError handling" do
    let(:record) { match_in_state("cancelled") }

    before do
      allow(sender).to receive(:refund_match)
        .and_raise(Starknet::TransactionSender::TransactionError, "starkli refund failed")
    end

    it "marks the OracleTransaction as failed" do
      described_class.new.perform(record.id) rescue nil
      expect(OracleTransaction.last.status).to eq("failed")
    end

    it "records the error_message on the OracleTransaction" do
      described_class.new.perform(record.id) rescue nil
      expect(OracleTransaction.last.error_message).to eq("starkli refund failed")
    end

    it "re-raises the error so ActiveJob can retry" do
      expect { described_class.new.perform(record.id) }
        .to raise_error(Starknet::TransactionSender::TransactionError)
    end
  end

  describe "nil oracle_tx safety" do
    let(:record) { match_in_state("cancelled") }

    before do
      allow(OracleTransaction).to receive(:create!).and_raise(ActiveRecord::RecordInvalid)
    end

    it "does not raise NoMethodError from oracle_tx&.update!" do
      expect { described_class.new.perform(record.id) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end
  end
end
