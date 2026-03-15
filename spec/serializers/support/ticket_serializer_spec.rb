# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::TicketSerializer do
  let(:user)    { create(:user) }
  let(:ticket)  { create(:support_ticket, user: user, subject: "Need help", status: "open") }
  let!(:user_msg)   { create(:support_message, ticket: ticket, sender: user, body: "First message.") }
  let!(:admin_msg)  { create(:support_message, :from_admin, ticket: ticket, body: "Admin reply.") }

  describe "#as_json" do
    subject(:result) { described_class.new(ticket).as_json }

    it "includes all expected keys" do
      expect(result.keys).to contain_exactly(
        :id, :subject, :status, :match_id, :created_at, :updated_at, :messages
      )
    end

    it "serializes the id" do
      expect(result[:id]).to eq(ticket.id)
    end

    it "serializes the subject" do
      expect(result[:subject]).to eq("Need help")
    end

    it "serializes the status" do
      expect(result[:status]).to eq("open")
    end

    it "serializes match_id as nil when no match is associated" do
      expect(result[:match_id]).to be_nil
    end

    it "serializes created_at as ISO 8601 string" do
      expect(result[:created_at]).to eq(ticket.created_at.iso8601)
    end

    it "serializes updated_at as ISO 8601 string" do
      expect(result[:updated_at]).to eq(ticket.updated_at.iso8601)
    end

    it "serializes messages as an ordered array" do
      expect(result[:messages]).to be_an(Array)
      expect(result[:messages].size).to eq(2)
    end

    it "serializes messages ordered by created_at ascending" do
      ids = result[:messages].map { |m| m[:id] }
      expect(ids).to eq([ user_msg.id, admin_msg.id ])
    end

    it "serializes each message with the expected keys" do
      expect(result[:messages].first).to include(:id, :body, :from_admin, :sender, :created_at)
    end

    context "when the ticket is linked to a match" do
      let(:game)            { create(:game) }
      let(:token)           { create(:token) }
      let(:match)           { create(:match, game: game, token: token) }
      let(:other_user)      { create(:user) }
      let(:ticket_with_match) { create(:support_ticket, user: other_user, match: match) }

      it "serializes the match_id" do
        result = described_class.new(ticket_with_match).as_json
        expect(result[:match_id]).to eq(match.id)
      end
    end
  end

  describe ".many" do
    let(:user2)   { create(:user) }
    let(:ticket2) { create(:support_ticket, user: user2, subject: "Another issue") }

    it "returns an array of serialized ticket hashes" do
      result = described_class.many([ ticket, ticket2 ])
      expect(result).to be_an(Array)
      expect(result.size).to eq(2)
      expect(result.first).to include(:id, :subject, :status)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "ticket with no messages" do
    let(:empty_ticket) { create(:support_ticket, user: create(:user)) }

    it "serializes messages as an empty array" do
      result = described_class.new(empty_ticket).as_json
      expect(result[:messages]).to eq([])
    end
  end

  describe "different statuses" do
    %w[in_progress closed resolved].each do |status|
      it "serializes #{status} status" do
        t = create(:support_ticket, status: status)
        result = described_class.new(t).as_json
        expect(result[:status]).to eq(status)
      end
    end
  end

  describe "ordered_messages with preloaded messages" do
    it "sorts by created_at when association is preloaded" do
      loaded_ticket = Support::Ticket.includes(:messages).find(ticket.id)
      result = described_class.new(loaded_ticket).as_json
      ids = result[:messages].map { |m| m[:id] }
      expect(ids).to eq([user_msg.id, admin_msg.id])
    end
  end
end
