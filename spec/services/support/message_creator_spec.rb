# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::MessageCreator do
  let(:user)   { create(:user) }
  let(:admin)  { create(:admin_user) }
  let(:ticket) { create(:support_ticket, user: user, status: "open") }

  def call(sender: user, body: "Hello, I need assistance.", ticket: self.ticket)
    described_class.new(ticket: ticket, sender: sender, body: body).call
  end

  describe "#call" do
    # -------------------------------------------------------------------------
    # Happy path
    # -------------------------------------------------------------------------
    it "creates a Support::Message" do
      expect { call }.to change(Support::Message, :count).by(1)
    end

    it "returns the created message" do
      result = call
      expect(result).to be_a(Support::Message)
      expect(result).to be_persisted
    end

    it "strips leading and trailing whitespace from body" do
      result = call(body: "  trimmed body  ")
      expect(result.body).to eq("trimmed body")
    end

    it "links the message to the ticket" do
      result = call
      expect(result.ticket).to eq(ticket)
    end

    it "sets the correct sender on the message" do
      result = call(sender: user)
      expect(result.sender).to eq(user)
    end

    it "touches the ticket's updated_at timestamp" do
      original_updated_at = ticket.updated_at
      travel_to(1.minute.from_now) { call }
      expect(ticket.reload.updated_at).to be > original_updated_at
    end

    # -------------------------------------------------------------------------
    # Auto-start: admin reply on an open ticket transitions it to in_progress
    # -------------------------------------------------------------------------
    context "when sender is an admin and ticket is open" do
      it "transitions the ticket to in_progress" do
        call(sender: admin)
        expect(ticket.reload).to be_in_progress
      end

      it "still creates the message" do
        expect { call(sender: admin) }.to change(Support::Message, :count).by(1)
      end
    end

    context "when sender is an admin and ticket is already in_progress" do
      let(:ticket) { create(:support_ticket, user: user, status: "in_progress") }

      it "does not raise" do
        expect { call(sender: admin) }.not_to raise_error
      end

      it "creates the message successfully" do
        expect { call(sender: admin) }.to change(Support::Message, :count).by(1)
      end
    end

    context "when sender is a user (not admin) and ticket is open" do
      it "does not transition the ticket to in_progress" do
        call(sender: user)
        expect(ticket.reload).to be_open
      end
    end

    # -------------------------------------------------------------------------
    # TicketClosedError — raised when ticket is not accepting messages
    # -------------------------------------------------------------------------
    context "when ticket is closed" do
      let(:ticket) { create(:support_ticket, user: user, status: "closed") }

      it "raises Support::MessageCreator::TicketClosedError" do
        expect { call }.to raise_error(Support::MessageCreator::TicketClosedError)
      end

      it "does not create a message" do
        expect {
          call rescue Support::MessageCreator::TicketClosedError
        }.not_to change(Support::Message, :count)
      end
    end

    context "when ticket is resolved" do
      let(:ticket) { create(:support_ticket, user: user, status: "resolved") }

      it "raises Support::MessageCreator::TicketClosedError" do
        expect { call }.to raise_error(Support::MessageCreator::TicketClosedError)
      end
    end

    # -------------------------------------------------------------------------
    # Sender type recording
    # -------------------------------------------------------------------------
    it "records sender_type as AdminUser when admin sends a message" do
      result = call(sender: admin)
      expect(result.sender_type).to eq("AdminUser")
    end

    it "records sender_type as User when user sends a message" do
      result = call(sender: user)
      expect(result.sender_type).to eq("User")
    end
  end
end
