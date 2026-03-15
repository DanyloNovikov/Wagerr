# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::TicketSummarySerializer do
  let(:user)   { create(:user, nickname: "game_hero") }
  let(:ticket) { create(:support_ticket, user: user, subject: "Urgent issue") }

  describe "#as_json" do
    context "when the ticket has messages" do
      subject(:result) { described_class.new(ticket).as_json }

      let!(:older_message) do
        create(:support_message, ticket: ticket, sender: user,
               body: "First message sent here.", created_at: 2.hours.ago)
      end
      let!(:newer_message) do
        create(:support_message, ticket: ticket, sender: user,
               body: "Follow-up message with more details added.", created_at: 1.hour.ago)
      end


      it "includes all expected keys" do
        expect(result.keys).to contain_exactly(
          :id, :subject, :status, :user_name, :user_id,
          :last_message_at, :last_message, :updated_at
        )
      end

      it "serializes the id" do
        expect(result[:id]).to eq(ticket.id)
      end

      it "serializes the subject" do
        expect(result[:subject]).to eq("Urgent issue")
      end

      it "serializes the status" do
        expect(result[:status]).to eq("open")
      end

      it "serializes user_name as the user display_name" do
        expect(result[:user_name]).to eq(user.display_name)
      end

      it "serializes user_id" do
        expect(result[:user_id]).to eq(user.id)
      end

      it "serializes last_message_at as the latest message's created_at ISO 8601" do
        expect(result[:last_message_at]).to eq(newer_message.created_at.iso8601)
      end

      it "serializes last_message as the latest message body (truncated to 80 chars)" do
        expect(result[:last_message]).to eq(newer_message.body.truncate(80))
      end

      it "serializes updated_at as ISO 8601 string" do
        expect(result[:updated_at]).to eq(ticket.updated_at.iso8601)
      end

      context "when the last message body is longer than 80 characters" do
        let!(:long_message) do
          create(:support_message, ticket: ticket, sender: user,
                 body: "A" * 100, created_at: 30.minutes.ago)
        end

        it "truncates last_message to 80 characters" do
          result = described_class.new(ticket).as_json
          expect(result[:last_message].length).to be <= 80
          expect(result[:last_message]).to end_with("...")
        end
      end
    end

    context "when the ticket has no messages" do
      subject(:result) { described_class.new(ticket).as_json }

      it "serializes last_message_at as nil" do
        expect(result[:last_message_at]).to be_nil
      end

      it "serializes last_message as nil" do
        expect(result[:last_message]).to be_nil
      end
    end
  end

  describe ".many" do
    let(:user2)   { create(:user) }
    let(:ticket2) { create(:support_ticket, user: user2, subject: "Another ticket") }

    it "returns an array of serialized summary hashes" do
      result = described_class.many([ ticket, ticket2 ])
      expect(result).to be_an(Array)
      expect(result.size).to eq(2)
      expect(result.first).to include(:id, :subject, :status, :user_name)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "user without nickname" do
    let(:no_nick_user) { create(:user, nickname: nil) }
    let(:ticket) { create(:support_ticket, user: no_nick_user) }

    it "uses abbreviated address as user_name" do
      result = described_class.new(ticket).as_json
      expect(result[:user_name]).to eq(no_nick_user.abbreviated_address)
    end
  end

  describe "last_message exactly 80 characters" do
    let!(:exact_msg) do
      create(:support_message, ticket: ticket, sender: user, body: "B" * 80)
    end

    it "does not truncate" do
      result = described_class.new(ticket).as_json
      expect(result[:last_message]).to eq("B" * 80)
      expect(result[:last_message]).not_to end_with("...")
    end
  end

  describe "preloaded messages" do
    let!(:msg) { create(:support_message, ticket: ticket, sender: user, body: "Preloaded") }

    it "works correctly with preloaded association" do
      loaded = Support::Ticket.includes(:messages).find(ticket.id)
      result = described_class.new(loaded).as_json
      expect(result[:last_message]).to eq("Preloaded")
    end
  end

  describe "different statuses" do
    %w[in_progress closed].each do |status|
      it "serializes #{status} status" do
        t = create(:support_ticket, status: status)
        result = described_class.new(t).as_json
        expect(result[:status]).to eq(status)
      end
    end
  end
end
