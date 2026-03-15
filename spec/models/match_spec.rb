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
      expect(match.wager_display).to eq("1 USDC")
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

      no_deposit_match = create(:match, status: "waiting")
      create(:match_player, match: no_deposit_match, role: "creator", deposited: false)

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

  describe "#creator" do
    it "returns the creator user when a creator match_player exists" do
      creator_user = create(:user)
      record = create(:match)
      create(:match_player, match: record, user: creator_user, role: "creator")

      expect(record.creator).to eq(creator_user)
    end

    it "returns nil when no match_players exist" do
      record = create(:match)

      expect(record.creator).to be_nil
    end
  end

  describe "#challenger" do
    it "returns the challenger user when a challenger match_player exists" do
      challenger_user = create(:user)
      record = create(:match)
      create(:match_player, :challenger, match: record, user: challenger_user)

      expect(record.challenger).to eq(challenger_user)
    end

    it "returns nil when no challenger exists" do
      record = create(:match)

      expect(record.challenger).to be_nil
    end
  end

  describe "#full?" do
    it "returns true when match_players count equals game max_players" do
      game = create(:game, max_players: 2)
      record = create(:match, game: game)
      create(:match_player, match: record, role: "creator")
      create(:match_player, :challenger, match: record, user: create(:user))

      expect(record.full?).to be(true)
    end

    it "returns false when match_players count is below max_players" do
      game = create(:game, max_players: 2)
      record = create(:match, game: game)
      create(:match_player, match: record, role: "creator")

      expect(record.full?).to be(false)
    end
  end

  describe "#both_deposited?" do
    it "returns true when at least 2 players have deposited" do
      record = create(:match, :with_players)

      expect(record.both_deposited?).to be(true)
    end

    it "returns false when only one player has deposited" do
      record = create(:match)
      create(:match_player, :deposited, match: record, role: "creator")
      create(:match_player, :challenger, match: record, user: create(:user))

      expect(record.both_deposited?).to be(false)
    end

    it "returns false when no players have deposited" do
      record = create(:match)

      expect(record.both_deposited?).to be(false)
    end
  end

  describe "AASM forfeit transition" do
    it "transitions from matched to verified via forfeit!" do
      record = create(:match, :matched)
      record.forfeit!

      expect(record).to be_verified
    end

    it "transitions from pending_verification to verified via forfeit!" do
      record = create(:match, :pending_verification)
      record.forfeit!

      expect(record).to be_verified
    end

    it "cannot forfeit from waiting state" do
      record = create(:match)

      expect { record.forfeit! }.to raise_error(AASM::InvalidTransition)
    end
  end

  describe "AASM resolve transition" do
    it "transitions from disputed to verified via resolve!" do
      record = create(:match, :disputed)
      record.resolve!

      expect(record).to be_verified
    end

    it "cannot resolve from waiting state" do
      record = create(:match)

      expect { record.resolve! }.to raise_error(AASM::InvalidTransition)
    end
  end

  describe "AASM cancel transition" do
    it "transitions from pending_deposits to cancelled via cancel!" do
      record = create(:match, :pending_deposits)
      record.cancel!

      expect(record).to be_cancelled
    end

    it "transitions from disputed to cancelled via cancel!" do
      record = create(:match, :disputed)
      record.cancel!

      expect(record).to be_cancelled
    end

    it "sets completed_at when cancelling" do
      record = create(:match)
      record.cancel!

      expect(record.completed_at).to be_present
    end

    it "cannot cancel from matched state" do
      record = create(:match, :matched)

      expect { record.cancel! }.to raise_error(AASM::InvalidTransition)
    end
  end

  describe "after_create set_contract_match_id callback" do
    it "sets contract_match_id to the record id after create" do
      record = create(:match)

      expect(record.contract_match_id).to eq(record.id.to_s)
    end

    it "does not overwrite an existing contract_match_id" do
      record = build(:match, contract_match_id: "custom-id-99")
      record.save!

      expect(record.contract_match_id).to eq("custom-id-99")
    end
  end

  describe "#enqueue_refund_if_deposited" do
    it "enqueues OracleRefundJob when deposited players exist" do
      record = create(:match)
      create(:match_player, :deposited, match: record, role: "creator")

      expect { record.enqueue_refund_if_deposited }
        .to have_enqueued_job(OracleRefundJob).with(record.id)
    end

    it "does not enqueue when no players have deposited" do
      record = create(:match)
      create(:match_player, match: record, role: "creator", deposited: false)

      expect { record.enqueue_refund_if_deposited }
        .not_to have_enqueued_job(OracleRefundJob)
    end

    it "does not enqueue when there are no players" do
      record = create(:match)

      expect { record.enqueue_refund_if_deposited }
        .not_to have_enqueued_job(OracleRefundJob)
    end
  end

  describe "#to_param" do
    it "returns the slug" do
      record = create(:match)
      expect(record.to_param).to eq(record.slug)
    end

    it "falls back to id when slug is nil" do
      record = create(:match)
      record.update_column(:slug, nil)
      expect(record.to_param).to eq(record.id.to_s)
    end
  end

  describe "slug generation" do
    it "generates a slug on create" do
      record = create(:match)
      expect(record.slug).to be_present
    end

    it "includes game slug in the generated slug" do
      game = create(:game, slug: "chess-com")
      record = create(:match, game: game)
      expect(record.slug).to start_with("chess-com-")
    end

    it "includes token code in the slug" do
      token = create(:token, code: "STRK")
      record = create(:match, token: token)
      expect(record.slug).to include("-strk-")
    end

    it "does not contain dots" do
      record = create(:match)
      expect(record.slug).not_to include(".")
    end

    it "generates unique slugs for different matches" do
      m1 = create(:match)
      m2 = create(:match)
      expect(m1.slug).not_to eq(m2.slug)
    end
  end

  describe ".reserve_id" do
    it "returns an integer" do
      id = described_class.reserve_id
      expect(id).to be_a(Integer)
    end

    it "returns incrementing values" do
      id1 = described_class.reserve_id
      id2 = described_class.reserve_id
      expect(id2).to be > id1
    end
  end

  describe "defaults" do
    it "defaults commission_rate to 3.5" do
      record = described_class.new
      expect(record.commission_rate).to eq(3.5)
    end

    it "defaults status to waiting" do
      record = described_class.new
      expect(record.status).to eq("waiting")
    end
  end

  describe "wager_amount_wei edge cases" do
    it "rejects an empty string" do
      record = build(:match, wager_amount_wei: "")
      expect(record).not_to be_valid
    end

    it "rejects nil" do
      record = build(:match, wager_amount_wei: nil)
      expect(record).not_to be_valid
    end

    it "rejects a value with decimals" do
      record = build(:match, wager_amount_wei: "1.5")
      expect(record).not_to be_valid
    end
  end
end
