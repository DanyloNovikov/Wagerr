# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::Ticket, type: :model do
  let(:user) { create(:user) }
  let(:ticket) { create(:support_ticket, user: user) }

  describe "associations" do
    it { is_expected.to belong_to(:user) }
    it { is_expected.to belong_to(:match).optional }

    it { expect(described_class.new).to have_many(:messages).class_name("Support::Message")
                                            .with_foreign_key(:support_ticket_id)
                                            .dependent(:destroy)
                                            .inverse_of(:ticket) }
  end

  describe "validations" do
    it { is_expected.to validate_presence_of(:subject) }
    it { is_expected.to validate_length_of(:subject).is_at_most(255) }

    it "is valid with a 255-character subject" do
      ticket = build(:support_ticket, subject: "A" * 255)
      expect(ticket).to be_valid
    end

    it "is invalid with a 256-character subject" do
      ticket = build(:support_ticket, subject: "A" * 256)
      expect(ticket).not_to be_valid
      expect(ticket.errors[:subject]).to be_present
    end

    it "is invalid with a blank subject" do
      ticket = build(:support_ticket, subject: "")
      expect(ticket).not_to be_valid
    end
  end

  describe "AASM states" do
    it "starts in the open state" do
      expect(ticket).to be_open
    end

    describe "event :start" do
      context "when ticket is open" do
        it "transitions to in_progress" do
          ticket.start!
          expect(ticket).to be_in_progress
        end
      end

      context "when ticket is in_progress" do
        let(:ticket) { create(:support_ticket, :in_progress) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.start! }.to raise_error(AASM::InvalidTransition)
        end
      end

      context "when ticket is resolved" do
        let(:ticket) { create(:support_ticket, :resolved) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.start! }.to raise_error(AASM::InvalidTransition)
        end
      end

      context "when ticket is closed" do
        let(:ticket) { create(:support_ticket, :closed) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.start! }.to raise_error(AASM::InvalidTransition)
        end
      end
    end

    describe "event :resolve" do
      context "when ticket is open" do
        it "transitions to resolved" do
          ticket.resolve!
          expect(ticket).to be_resolved
        end
      end

      context "when ticket is in_progress" do
        let(:ticket) { create(:support_ticket, :in_progress) }

        it "transitions to resolved" do
          ticket.resolve!
          expect(ticket).to be_resolved
        end
      end

      context "when ticket is closed" do
        let(:ticket) { create(:support_ticket, :closed) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.resolve! }.to raise_error(AASM::InvalidTransition)
        end
      end
    end

    describe "event :close" do
      context "when ticket is open" do
        it "transitions to closed" do
          ticket.close!
          expect(ticket).to be_closed
        end
      end

      context "when ticket is in_progress" do
        let(:ticket) { create(:support_ticket, :in_progress) }

        it "transitions to closed" do
          ticket.close!
          expect(ticket).to be_closed
        end
      end

      context "when ticket is resolved" do
        let(:ticket) { create(:support_ticket, :resolved) }

        it "transitions to closed" do
          ticket.close!
          expect(ticket).to be_closed
        end
      end

      context "when ticket is already closed" do
        let(:ticket) { create(:support_ticket, :closed) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.close! }.to raise_error(AASM::InvalidTransition)
        end
      end
    end

    describe "event :reopen" do
      context "when ticket is resolved" do
        let(:ticket) { create(:support_ticket, :resolved) }

        it "transitions back to open" do
          ticket.reopen!
          expect(ticket).to be_open
        end
      end

      context "when ticket is closed" do
        let(:ticket) { create(:support_ticket, :closed) }

        it "transitions back to open" do
          ticket.reopen!
          expect(ticket).to be_open
        end
      end

      context "when ticket is open" do
        it "raises AASM::InvalidTransition" do
          expect { ticket.reopen! }.to raise_error(AASM::InvalidTransition)
        end
      end

      context "when ticket is in_progress" do
        let(:ticket) { create(:support_ticket, :in_progress) }

        it "raises AASM::InvalidTransition" do
          expect { ticket.reopen! }.to raise_error(AASM::InvalidTransition)
        end
      end
    end
  end

  describe ".active" do
    let!(:open_ticket)        { create(:support_ticket, status: "open") }
    let!(:in_progress_ticket) { create(:support_ticket, status: "in_progress") }
    let!(:resolved_ticket)    { create(:support_ticket, status: "resolved") }
    let!(:closed_ticket)      { create(:support_ticket, status: "closed") }

    it "includes open tickets" do
      expect(described_class.active).to include(open_ticket)
    end

    it "includes in_progress tickets" do
      expect(described_class.active).to include(in_progress_ticket)
    end

    it "excludes resolved tickets" do
      expect(described_class.active).not_to include(resolved_ticket)
    end

    it "excludes closed tickets" do
      expect(described_class.active).not_to include(closed_ticket)
    end
  end

  describe ".for_admin" do
    let!(:older_ticket) { create(:support_ticket, updated_at: 2.days.ago) }
    let!(:newer_ticket) { create(:support_ticket, updated_at: 1.day.ago) }

    it "orders by updated_at descending" do
      ids = described_class.for_admin.map(&:id)
      expect(ids.index(newer_ticket.id)).to be < ids.index(older_ticket.id)
    end

    it "eager-loads user and messages associations" do
      relation = described_class.for_admin
      expect(relation.first.association(:user)).to be_loaded
      expect(relation.first.association(:messages)).to be_loaded
    end
  end

  describe "#accepting_messages?" do
    it "returns true when ticket is open" do
      expect(ticket.accepting_messages?).to be true
    end

    it "returns true when ticket is in_progress" do
      in_progress = create(:support_ticket, :in_progress)
      expect(in_progress.accepting_messages?).to be true
    end

    it "returns false when ticket is resolved" do
      resolved = create(:support_ticket, :resolved)
      expect(resolved.accepting_messages?).to be false
    end

    it "returns false when ticket is closed" do
      closed = create(:support_ticket, :closed)
      expect(closed.accepting_messages?).to be false
    end
  end

  describe "match association" do
    it "can be created without a match" do
      expect(create(:support_ticket)).to be_persisted
    end

    it "can be linked to a match" do
      game = create(:game)
      token = create(:token)
      match = create(:match, game: game, token: token)
      ticket = create(:support_ticket, match: match)
      expect(ticket.match).to eq(match)
    end
  end

  describe "one active ticket per user constraint" do
    it "allows a second ticket once the first is closed" do
      first = create(:support_ticket, user: user, subject: "First issue")
      first.close!
      second = create(:support_ticket, user: user, subject: "Second issue")
      expect(second).to be_persisted
    end

    it "prevents two active tickets for the same user" do
      create(:support_ticket, user: user, subject: "First issue")
      expect {
        create(:support_ticket, user: user, subject: "Second issue")
      }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe ".active scope count" do
    it "returns only open and in_progress tickets" do
      create(:support_ticket, status: "open")
      create(:support_ticket, status: "in_progress")
      create(:support_ticket, status: "resolved")
      create(:support_ticket, status: "closed")

      expect(described_class.active.count).to eq(2)
    end
  end
end
