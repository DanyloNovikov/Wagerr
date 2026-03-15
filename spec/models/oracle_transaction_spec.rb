# frozen_string_literal: true

require "rails_helper"

RSpec.describe OracleTransaction, type: :model do
  describe "associations" do
    it { is_expected.to belong_to(:match) }
    it { is_expected.to belong_to(:verification).optional }
  end

  describe "validations" do
    subject { build(:oracle_transaction) }

    it { is_expected.to validate_presence_of(:action) }
    it { is_expected.to validate_inclusion_of(:action).in_array(%w[settle_winner refund flag_dispute]) }

    it { is_expected.to validate_presence_of(:status) }
    it { is_expected.to validate_inclusion_of(:status).in_array(%w[pending signed submitted confirmed failed]) }
  end

  describe "factory" do
    it "creates a valid record with default traits" do
      expect(build(:oracle_transaction)).to be_valid
    end

    it "persists successfully" do
      expect { create(:oracle_transaction) }.to change(OracleTransaction, :count).by(1)
    end

    it "creates a valid :signed record" do
      expect(build(:oracle_transaction, :signed)).to be_valid
    end

    it "creates a valid :submitted record" do
      expect(build(:oracle_transaction, :submitted)).to be_valid
    end

    it "creates a valid :confirmed record" do
      expect(build(:oracle_transaction, :confirmed)).to be_valid
    end

    it "creates a valid :failed record" do
      expect(build(:oracle_transaction, :failed)).to be_valid
    end

    it "creates a valid :refund record" do
      expect(build(:oracle_transaction, :refund)).to be_valid
    end

    it "creates a valid :flag_dispute record" do
      expect(build(:oracle_transaction, :flag_dispute)).to be_valid
    end
  end

  describe "defaults" do
    it "defaults status to pending" do
      record = described_class.new
      expect(record.status).to eq("pending")
    end
  end

  describe "invalid values" do
    it "rejects an unknown action" do
      record = build(:oracle_transaction, action: "unknown")
      expect(record).not_to be_valid
      expect(record.errors[:action]).to be_present
    end

    it "rejects an unknown status" do
      record = build(:oracle_transaction, status: "processing")
      expect(record).not_to be_valid
      expect(record.errors[:status]).to be_present
    end
  end

  describe "optional fields" do
    let(:record) { create(:oracle_transaction) }

    it "stores and retrieves payload as JSON" do
      record.update!(payload: { match_id: "123", winner: "0xabc" })
      expect(record.reload.payload).to eq({ "match_id" => "123", "winner" => "0xabc" })
    end

    it "stores and retrieves tx_hash" do
      record.update!(tx_hash: "0xdeadbeef")
      expect(record.reload.tx_hash).to eq("0xdeadbeef")
    end

    it "stores and retrieves error_message" do
      record.update!(error_message: "starkli invoke failed")
      expect(record.reload.error_message).to eq("starkli invoke failed")
    end

    it "stores and retrieves signature" do
      record.update!(signature: "0xsig123")
      expect(record.reload.signature).to eq("0xsig123")
    end
  end

  describe "status lifecycle" do
    let(:record) { create(:oracle_transaction) }

    it "can transition from pending to confirmed" do
      record.update!(status: "confirmed", tx_hash: "0xabc")
      expect(record.reload.status).to eq("confirmed")
    end

    it "can transition from pending to failed with error" do
      record.update!(status: "failed", error_message: "timeout")
      expect(record.reload.status).to eq("failed")
      expect(record.error_message).to eq("timeout")
    end
  end
end
