# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournament, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:title) }
    it { is_expected.to validate_length_of(:title).is_at_least(2).is_at_most(60) }
    it { is_expected.to validate_presence_of(:entry_fee_wei) }
    it { is_expected.to validate_numericality_of(:commission_rate).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100) }

    it "accepts a numeric string entry_fee_wei" do
      tournament = build(:tournament, entry_fee_wei: "100000000000000000")
      expect(tournament).to be_valid
    end

    it "rejects a non-numeric entry_fee_wei" do
      tournament = build(:tournament, entry_fee_wei: "notanumber")
      expect(tournament).not_to be_valid
      expect(tournament.errors[:entry_fee_wei]).to include("must be a numeric string")
    end

    it "rejects empty entry_fee_wei" do
      tournament = build(:tournament, entry_fee_wei: "")
      expect(tournament).not_to be_valid
    end

    it "rejects a 1-character title" do
      tournament = build(:tournament, title: "A")
      expect(tournament).not_to be_valid
    end

    it "accepts a 2-character title" do
      tournament = build(:tournament, title: "AB")
      expect(tournament).to be_valid
    end

    it "accepts a 60-character title" do
      tournament = build(:tournament, title: "A" * 60)
      expect(tournament).to be_valid
    end

    it "rejects a 61-character title" do
      tournament = build(:tournament, title: "A" * 61)
      expect(tournament).not_to be_valid
    end
  end

  describe "associations" do
    it { is_expected.to belong_to(:game) }
    it { is_expected.to belong_to(:token) }
    it { is_expected.to belong_to(:creator).class_name("User") }
    it { is_expected.to belong_to(:winner).class_name("User").optional }
    it { is_expected.to have_many(:tournament_participants).dependent(:destroy) }
    it { is_expected.to have_many(:tournament_matches).dependent(:destroy) }
    it { is_expected.to have_many(:participants).through(:tournament_participants).source(:user) }
  end

  describe "AASM state machine" do
    let(:record) { create(:tournament) }

    it "starts in draft state" do
      expect(record).to be_draft
    end

    it "transitions from draft to registration via open_registration" do
      record.open_registration!
      expect(record).to be_registration
    end

    it "transitions from registration to locked via lock_bracket" do
      record = create(:tournament, :registration)
      record.lock_bracket!
      expect(record).to be_locked
    end

    it "transitions from locked to in_progress via start and sets started_at" do
      record = create(:tournament, :locked)
      freeze_time do
        record.start!
        expect(record).to be_in_progress
        expect(record.reload.started_at).to be_within(1.second).of(Time.current)
      end
    end

    it "transitions from in_progress to completed via complete and sets completed_at" do
      record = create(:tournament, :in_progress)
      freeze_time do
        record.complete!
        expect(record).to be_completed
        expect(record.reload.completed_at).to be_within(1.second).of(Time.current)
      end
    end

    it "transitions from draft to cancelled via cancel" do
      record.cancel!
      expect(record).to be_cancelled
    end

    it "transitions from registration to cancelled via cancel" do
      record = create(:tournament, :registration)
      record.cancel!
      expect(record).to be_cancelled
    end

    it "transitions from locked to cancelled via cancel" do
      record = create(:tournament, :locked)
      record.cancel!
      expect(record).to be_cancelled
    end

    it "sets completed_at when cancelled" do
      freeze_time do
        record.cancel!
        expect(record.reload.completed_at).to be_within(1.second).of(Time.current)
      end
    end

    it "cannot transition from in_progress to cancelled" do
      record = create(:tournament, :in_progress)
      expect { record.cancel! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot transition from draft directly to in_progress" do
      expect { record.start! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot transition from completed to any state" do
      record = create(:tournament, :completed)
      expect { record.cancel! }.to raise_error(AASM::InvalidTransition)
    end
  end

  describe ".open_lobby" do
    let!(:token) { create(:token) }

    it "returns tournaments in registration status that are public" do
      public_tournament = create(:tournament, :registration, private: false)
      expect(described_class.open_lobby).to include(public_tournament)
    end

    it "excludes private tournaments" do
      create(:tournament, :registration, :private)
      expect(described_class.open_lobby).to be_empty
    end

    it "excludes draft tournaments" do
      create(:tournament, status: "draft", private: false)
      expect(described_class.open_lobby).to be_empty
    end

    it "excludes in_progress tournaments" do
      create(:tournament, :in_progress, private: false)
      expect(described_class.open_lobby).to be_empty
    end

    it "orders by created_at descending" do
      older = create(:tournament, :registration, private: false, created_at: 2.hours.ago)
      newer = create(:tournament, :registration, private: false, created_at: 1.hour.ago)
      expect(described_class.open_lobby.to_a).to eq([ newer, older ])
    end
  end

  describe "#full?" do
    it "returns false when participant count is below max" do
      tournament = create(:tournament, max_participants: 4)
      create(:tournament_participant, tournament: tournament)
      expect(tournament.full?).to be(false)
    end

    it "returns true when participant count equals max_participants" do
      tournament = create(:tournament, max_participants: 4, total_rounds: 2)
      create_list(:tournament_participant, 4, tournament: tournament)
      expect(tournament.full?).to be(true)
    end
  end

  describe "#participants_count" do
    it "returns the number of tournament participants" do
      tournament = create(:tournament, :with_participants, participant_count: 3)
      expect(tournament.participants_count).to eq(3)
    end

    it "returns 0 when there are no participants" do
      tournament = create(:tournament)
      expect(tournament.participants_count).to eq(0)
    end
  end

  describe "#entry_fee_display" do
    it "formats the fee using token decimals and symbol" do
      token = create(:token, decimals: 18, symbol: "STRK")
      tournament = build(:tournament, entry_fee_wei: "100000000000000000", token: token)
      expect(tournament.entry_fee_display).to eq("0.1 STRK")
    end

    it "handles USDC with 6 decimals" do
      token = create(:token, :usdc)
      tournament = build(:tournament, entry_fee_wei: "1000000", token: token)
      expect(tournament.entry_fee_display).to eq("1 USDC")
    end
  end

  describe ".generate_unique_invite_code" do
    it "returns an 8-character uppercase alphanumeric string" do
      code = described_class.generate_unique_invite_code
      expect(code).to match(/\A[A-Z0-9]{8}\z/)
    end

    it "retries when the generated code collides with an existing tournament code" do
      create(:tournament, :private, invite_code: "AAAAAAAA")
      call_count = 0
      allow(SecureRandom).to receive(:alphanumeric).with(8) do
        call_count += 1
        call_count == 1 ? "aaaaaaaa" : "bbbbbbbb"
      end

      code = described_class.generate_unique_invite_code
      expect(code).to eq("BBBBBBBB")
    end

    it "does not cross-check match invite codes (DB unique index handles collisions)" do
      create(:match, invite_code: "CCCCCCCC")
      allow(SecureRandom).to receive(:alphanumeric).with(8).and_return("cccccccc")

      code = described_class.generate_unique_invite_code
      expect(code).to eq("CCCCCCCC")
    end
  end

  describe "#generate_invite_code!" do
    let(:record) { create(:tournament) }

    it "sets an 8-character alphanumeric uppercase invite code" do
      record.generate_invite_code!
      expect(record.invite_code).to match(/\A[A-Z0-9]{8}\z/)
    end

    it "persists the invite code to the database" do
      record.generate_invite_code!
      expect(record.reload.invite_code).to be_present
    end
  end

  describe "#invite_path" do
    it "returns the tournament invite path when invite_code is present" do
      tournament = build(:tournament, invite_code: "ABCD1234")
      expect(tournament.invite_path).to eq("/tournament-invite/ABCD1234")
    end

    it "returns nil when invite_code is blank" do
      tournament = build(:tournament, invite_code: nil)
      expect(tournament.invite_path).to be_nil
    end
  end

  describe "private attribute default" do
    it "defaults private to false" do
      tournament = create(:tournament)
      expect(tournament.private).to be(false)
    end

    it "can be set to true via the :private trait" do
      tournament = create(:tournament, :private)
      expect(tournament.private).to be(true)
    end
  end

  describe "defaults" do
    it "defaults status to draft" do
      tournament = described_class.new
      expect(tournament.status).to eq("draft")
    end

    it "defaults commission_rate to 3.5" do
      tournament = described_class.new
      expect(tournament.commission_rate).to eq(3.5)
    end

    it "defaults current_round to 0" do
      tournament = described_class.new
      expect(tournament.current_round).to eq(0)
    end

    it "defaults prize_pool_wei to '0'" do
      tournament = described_class.new
      expect(tournament.prize_pool_wei).to eq("0")
    end
  end

  describe "#to_param" do
    it "returns the slug" do
      tournament = create(:tournament)
      expect(tournament.to_param).to eq(tournament.slug)
    end

    it "falls back to id when slug is nil" do
      tournament = create(:tournament)
      tournament.update_column(:slug, nil)
      expect(tournament.to_param).to eq(tournament.id.to_s)
    end
  end

  describe "slug generation" do
    it "generates a slug on create" do
      tournament = create(:tournament)
      expect(tournament.slug).to be_present
    end

    it "includes game slug in the generated slug" do
      game = create(:game, slug: "chess-com")
      tournament = create(:tournament, game: game)
      expect(tournament.slug).to start_with("chess-com-")
    end

    it "includes parameterized title in the slug" do
      tournament = create(:tournament, title: "Grand Prix")
      expect(tournament.slug).to include("grand-prix")
    end

    it "includes token code in the slug" do
      token = create(:token, code: "STRK")
      tournament = create(:tournament, token: token)
      expect(tournament.slug).to include("-strk-")
    end

    it "does not contain dots" do
      tournament = create(:tournament)
      expect(tournament.slug).not_to include(".")
    end

    it "generates unique slugs" do
      t1 = create(:tournament)
      t2 = create(:tournament)
      expect(t1.slug).not_to eq(t2.slug)
    end
  end

  describe "invalid AASM transitions" do
    it "cannot complete from draft" do
      tournament = create(:tournament)
      expect { tournament.complete! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot complete from registration" do
      tournament = create(:tournament, :registration)
      expect { tournament.complete! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot complete from locked" do
      tournament = create(:tournament, :locked)
      expect { tournament.complete! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot open_registration from in_progress" do
      tournament = create(:tournament, :in_progress)
      expect { tournament.open_registration! }.to raise_error(AASM::InvalidTransition)
    end

    it "cannot cancel from cancelled" do
      tournament = create(:tournament)
      tournament.cancel!
      expect { tournament.cancel! }.to raise_error(AASM::InvalidTransition)
    end
  end
end
