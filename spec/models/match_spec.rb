# frozen_string_literal: true

require "rails_helper"

RSpec.describe Match, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:wager_amount_wei) }
    it { is_expected.to validate_numericality_of(:commission_rate).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100) }
  end

  describe "associations" do
    it { is_expected.to belong_to(:game) }
    it { is_expected.to belong_to(:token) }
    it { is_expected.to belong_to(:winner).class_name("User").optional }
    it { is_expected.to have_many(:match_players).dependent(:destroy) }
    it { is_expected.to have_many(:players).through(:match_players) }
    it { is_expected.to have_many(:verifications).dependent(:destroy) }
  end

  describe "wager_amount_wei format" do
    it "accepts numeric string" do
      match = build(:match, wager_amount_wei: "100000000000000000")
      expect(match).to be_valid
    end

    it "rejects non-numeric string" do
      match = build(:match, wager_amount_wei: "abc")
      expect(match).not_to be_valid
    end
  end

  describe "AASM state machine" do
    let(:match) { create(:match) }

    it "starts in waiting state" do
      expect(match).to be_waiting
    end

    it "transitions from waiting to pending_deposits via join_match" do
      match.join_match!
      expect(match).to be_pending_deposits
    end

    it "transitions from pending_deposits to matched via confirm_funded" do
      match.join_match!
      match.confirm_funded!
      expect(match).to be_matched
      expect(match.started_at).to be_present
    end

    it "transitions from matched to pending_verification" do
      match.join_match!
      match.confirm_funded!
      match.submit_result!
      expect(match).to be_pending_verification
    end

    it "transitions from pending_verification to verified" do
      match.join_match!
      match.confirm_funded!
      match.submit_result!
      match.verify!
      expect(match).to be_verified
    end

    it "transitions from verified to settled" do
      match.join_match!
      match.confirm_funded!
      match.submit_result!
      match.verify!
      match.settle!
      expect(match).to be_settled
      expect(match.completed_at).to be_present
    end

    it "transitions from waiting to cancelled" do
      match.cancel!
      expect(match).to be_cancelled
    end

    it "transitions from pending_verification to disputed" do
      match.join_match!
      match.confirm_funded!
      match.submit_result!
      match.dispute!
      expect(match).to be_disputed
    end

    it "cannot go from waiting directly to verified" do
      expect { match.verify! }.to raise_error(AASM::InvalidTransition)
    end
  end

  describe "#wager_display" do
    it "formats wager amount with token decimals" do
      token = create(:token, decimals: 18, symbol: "STRK")
      match = build(:match, wager_amount_wei: "100000000000000000", token: token)
      expect(match.wager_display).to eq("0.1 STRK")
    end

    it "handles USDC with 6 decimals" do
      token = create(:token, :usdc)
      match = build(:match, wager_amount_wei: "1000000", token: token)
      expect(match.wager_display).to eq("1.0 USDC")
    end
  end

  describe "#currency" do
    it "delegates to token code" do
      token = create(:token)
      match = build(:match, token: token)
      expect(match.currency).to eq("STRK")
    end
  end

  describe "#token_contract_address" do
    it "delegates to token contract address" do
      token = create(:token)
      match = build(:match, token: token)
      expect(match.token_contract_address).to eq(token.contract_address)
    end
  end

  describe ".open_lobby" do
    it "returns waiting matches where creator has deposited" do
      open_match = create(:match, status: "waiting")
      create(:match_player, match: open_match, role: "creator", deposited: true)

      # Match without deposit should not appear
      no_deposit_match = create(:match, status: "waiting")
      create(:match_player, match: no_deposit_match, role: "creator", deposited: false)

      # Matched match should not appear
      create(:match, status: "matched")

      expect(described_class.open_lobby).to eq([ open_match ])
    end

    it "excludes private matches" do
      public_match = create(:match, status: "waiting", private: false)
      create(:match_player, match: public_match, role: "creator", deposited: true)

      private_match = create(:match, status: "waiting", private: true, invite_code: "ABCD1234")
      create(:match_player, match: private_match, role: "creator", deposited: true)

      expect(described_class.open_lobby).to eq([ public_match ])
    end

    it "does not exclude public matches" do
      public_match = create(:match, status: "waiting", private: false)
      create(:match_player, match: public_match, role: "creator", deposited: true)

      expect(described_class.open_lobby).to include(public_match)
    end
  end

  describe "#generate_invite_code!" do
    let(:record) { create(:match) }

    it "sets an 8-character alphanumeric uppercase invite code" do
      record.generate_invite_code!

      expect(record.invite_code).to match(/\A[A-Z0-9]{8}\z/)
    end

    it "persists the invite code to the database" do
      record.generate_invite_code!

      expect(record.reload.invite_code).to be_present
    end

    it "generates a unique code when a collision occurs" do
      create(:match, invite_code: "AAAAAAAA")

      # Force the first SecureRandom call to return the colliding code,
      # then a unique one on the second attempt.
      call_count = 0
      allow(SecureRandom).to receive(:alphanumeric).with(8) do
        call_count += 1
        call_count == 1 ? "aaaaaaaa" : "bbbbbbbb"
      end

      record.generate_invite_code!

      expect(record.reload.invite_code).to eq("BBBBBBBB")
    end

    it "does not produce a code that already exists" do
      record.generate_invite_code!
      other = create(:match)
      other.generate_invite_code!

      expect(record.invite_code).not_to eq(other.invite_code)
    end
  end

  describe "#invite_path" do
    it "returns the invite path when invite_code is present" do
      match = build(:match, invite_code: "ABCD1234")

      expect(match.invite_path).to eq("/invite/ABCD1234")
    end

    it "returns nil when invite_code is blank" do
      match = build(:match, invite_code: nil)

      expect(match.invite_path).to be_nil
    end
  end

  describe "private attribute defaults" do
    it "defaults private to false" do
      match = create(:match)

      expect(match.private).to be(false)
    end

    it "can be set to true" do
      match = create(:match, :private)

      expect(match.private).to be(true)
    end
  end
end
