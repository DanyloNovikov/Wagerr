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
end
