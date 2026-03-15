# frozen_string_literal: true

require "rails_helper"

RSpec.describe SupportAdminChannel, type: :channel do
  let(:admin_user) { create(:admin_user) }
  let(:user)       { create(:user) }
  let(:ticket)     { create(:support_ticket, user: user, status: "open") }

  before do
    allow(ActionCable.server).to receive(:broadcast)
  end

  describe "#subscribed" do
    context "when connected as an admin user" do
      before { stub_connection(current_user: nil, current_admin_user: admin_user) }

      it "confirms the subscription" do
        subscribe
        expect(subscription).to be_confirmed
      end

      it "streams from the support_admin channel" do
        subscribe
        expect(subscription.streams).to include("support_admin")
      end
    end

    context "when connected without an admin user" do
      before { stub_connection(current_user: user, current_admin_user: nil) }

      it "rejects the subscription" do
        subscribe
        expect(subscription).to be_rejected
      end
    end

    context "when neither user nor admin is present" do
      before { stub_connection(current_user: nil, current_admin_user: nil) }

      it "rejects the subscription" do
        subscribe
        expect(subscription).to be_rejected
      end
    end
  end

  describe "#unsubscribed" do
    before do
      stub_connection(current_user: nil, current_admin_user: admin_user)
      subscribe
    end

    it "does not raise" do
      expect { subscription.unsubscribe_from_channel }.not_to raise_error
    end
  end

  describe "#reply" do
    before do
      stub_connection(current_user: nil, current_admin_user: admin_user)
      subscribe
    end

    context "with valid ticket_id and body" do
      it "creates a Support::Message" do
        expect {
          perform :reply, ticket_id: ticket.id, body: "We are looking into this."
        }.to change(Support::Message, :count).by(1)
      end

      it "creates the message with the admin as sender" do
        perform :reply, ticket_id: ticket.id, body: "We are looking into this."
        message = Support::Message.last
        expect(message.sender).to eq(admin_user)
        expect(message.sender_type).to eq("AdminUser")
      end

      it "broadcasts the serialized message to the ticket channel" do
        perform :reply, ticket_id: ticket.id, body: "We are looking into this."
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_ticket_#{ticket.id}", hash_including(:id, :body, :from_admin))
      end

      it "broadcasts the updated ticket summary to the admin channel" do
        perform :reply, ticket_id: ticket.id, body: "We are looking into this."
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_admin", hash_including(type: "new_message"))
      end

      it "auto-starts an open ticket when admin replies" do
        perform :reply, ticket_id: ticket.id, body: "Starting investigation."
        expect(ticket.reload).to be_in_progress
      end
    end

    context "when ticket_id is not found" do
      it "transmits a ticket-not-found error" do
        perform :reply, ticket_id: 999_999, body: "Some reply."
        expect(transmissions.last).to include("error" => "Ticket not found")
      end

      it "does not create a message" do
        expect {
          perform :reply, ticket_id: 999_999, body: "Some reply."
        }.not_to change(Support::Message, :count)
      end
    end

    context "when body is blank" do
      it "transmits a blank-body error" do
        perform :reply, ticket_id: ticket.id, body: "   "
        expect(transmissions.last).to include("error" => "Body cannot be blank")
      end

      it "does not create a message" do
        expect {
          perform :reply, ticket_id: ticket.id, body: ""
        }.not_to change(Support::Message, :count)
      end
    end

    context "when body exceeds 4000 characters" do
      it "transmits a too-long error" do
        perform :reply, ticket_id: ticket.id, body: "A" * 4001
        expect(transmissions.last).to include("error" => "Body too long")
      end

      it "does not create a message" do
        expect {
          perform :reply, ticket_id: ticket.id, body: "A" * 4001
        }.not_to change(Support::Message, :count)
      end
    end

    context "when ticket_id is nil" do
      it "transmits a ticket-not-found error" do
        perform :reply, ticket_id: nil, body: "Some reply."
        expect(transmissions.last).to include("error" => "Ticket not found")
      end
    end

    context "when body is nil (missing key)" do
      it "transmits a blank-body error" do
        perform :reply, ticket_id: ticket.id
        expect(transmissions.last).to include("error" => "Body cannot be blank")
      end
    end

    context "when body is exactly 4000 characters" do
      it "creates the message successfully" do
        expect {
          perform :reply, ticket_id: ticket.id, body: "A" * 4000
        }.to change(Support::Message, :count).by(1)
      end
    end

    context "when the ticket is in_progress" do
      let(:ticket) { create(:support_ticket, user: user, status: "in_progress") }

      it "creates a message" do
        expect {
          perform :reply, ticket_id: ticket.id, body: "Following up."
        }.to change(Support::Message, :count).by(1)
      end

      it "does not change ticket status" do
        perform :reply, ticket_id: ticket.id, body: "Following up."
        expect(ticket.reload).to be_in_progress
      end
    end

    context "when the ticket is not accepting messages (resolved)" do
      let(:ticket) { create(:support_ticket, user: user, status: "resolved") }

      it "transmits a not-accepting-messages error" do
        perform :reply, ticket_id: ticket.id, body: "Late reply."
        expect(transmissions.last).to include("error" => "Ticket is not accepting messages")
      end

      it "does not create a message" do
        expect {
          perform :reply, ticket_id: ticket.id, body: "Late reply."
        }.not_to change(Support::Message, :count)
      end
    end
  end
end
