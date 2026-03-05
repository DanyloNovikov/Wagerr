# frozen_string_literal: true

require "rails_helper"

RSpec.describe SupportTicketChannel, type: :channel do
  let(:user)   { create(:user) }
  let(:ticket) { create(:support_ticket, user: user, status: "open") }

  before do
    stub_connection(current_user: user, current_admin_user: nil)
    allow(ActionCable.server).to receive(:broadcast)
    # Stub cache to avoid null_store returning nil from increment
    allow(Rails.cache).to receive(:write)
    allow(Rails.cache).to receive(:increment).and_return(1)
  end

  # ---------------------------------------------------------------------------
  # #subscribed
  # ---------------------------------------------------------------------------
  describe "#subscribed" do
    context "when the user has an active open ticket" do
      let!(:ticket) { create(:support_ticket, user: user, status: "open") }

      it "confirms the subscription" do
        subscribe
        expect(subscription).to be_confirmed
      end

      it "streams from the correct ticket channel" do
        subscribe
        expect(subscription.streams).to include("support_ticket_#{ticket.id}")
      end
    end

    context "when the user has an in_progress ticket" do
      let!(:ticket) { create(:support_ticket, user: user, status: "in_progress") }

      it "confirms the subscription" do
        subscribe
        expect(subscription).to be_confirmed
      end

      it "streams from the in_progress ticket channel" do
        subscribe
        expect(subscription.streams).to include("support_ticket_#{ticket.id}")
      end
    end

    context "when the user has no active ticket" do
      it "rejects the subscription" do
        subscribe
        expect(subscription).to be_rejected
      end
    end

    context "when the user only has a closed ticket" do
      let!(:closed_ticket) { create(:support_ticket, user: user, status: "closed") }

      it "rejects the subscription" do
        subscribe
        expect(subscription).to be_rejected
      end
    end
  end

  # ---------------------------------------------------------------------------
  # #send_message
  # ---------------------------------------------------------------------------
  describe "#send_message" do
    let!(:ticket) { create(:support_ticket, user: user, status: "open") }

    before { subscribe }

    context "with a valid message body" do
      it "creates a Support::Message" do
        expect {
          perform :send_message, body: "I need help with my account."
        }.to change(Support::Message, :count).by(1)
      end

      it "broadcasts the serialized message to the ticket channel" do
        perform :send_message, body: "I need help with my account."
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_ticket_#{ticket.id}", hash_including(:id, :body, :from_admin))
      end

      it "broadcasts a new_message event to the admin channel" do
        perform :send_message, body: "I need help with my account."
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_admin", hash_including(type: "new_message"))
      end
    end

    context "when body is blank" do
      it "transmits a blank-message error" do
        perform :send_message, body: ""
        expect(transmissions.last).to include("error" => "Message cannot be blank")
      end

      it "does not create a message" do
        expect {
          perform :send_message, body: "   "
        }.not_to change(Support::Message, :count)
      end
    end

    context "when body exceeds 4000 characters" do
      it "transmits a too-long error" do
        perform :send_message, body: "A" * 4001
        expect(transmissions.last).to include("error" => "Message too long")
      end

      it "does not create a message" do
        expect {
          perform :send_message, body: "A" * 4001
        }.not_to change(Support::Message, :count)
      end
    end

    context "when the ticket is no longer accepting messages (closed)" do
      before do
        # Force-close the ticket in the DB after the subscription set @ticket
        ticket.update_column(:status, "closed")
      end

      it "transmits a ticket-closed error" do
        perform :send_message, body: "Any message"
        expect(transmissions.last).to include("error" => "Ticket is closed")
      end

      it "does not create a message" do
        expect {
          perform :send_message, body: "Any message"
        }.not_to change(Support::Message, :count)
      end
    end

    context "when rate limit is exceeded" do
      before do
        allow(Rails.cache).to receive(:increment)
          .and_return(SupportTicketChannel::RATE_LIMIT_MAX + 1)
      end

      it "transmits a rate-limit error" do
        perform :send_message, body: "One more message"
        expect(transmissions.last).to include("error" => "Rate limit exceeded")
      end

      it "does not create a message" do
        expect {
          perform :send_message, body: "One more message"
        }.not_to change(Support::Message, :count)
      end
    end

    context "when within the rate limit" do
      before do
        allow(Rails.cache).to receive(:increment).and_return(1)
      end

      it "initialises the rate-limit window counter via cache write" do
        perform :send_message, body: "Valid message."
        expect(Rails.cache).to have_received(:write)
          .with("support_rate:#{user.id}", 0, hash_including(expires_in: SupportTicketChannel::RATE_LIMIT_WINDOW.seconds, unless_exist: true))
      end
    end
  end
end
