# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::MessageSerializer do
  let(:user)    { create(:user, nickname: "player_one") }
  let(:admin)   { create(:admin_user) }
  let(:ticket)  { create(:support_ticket, user: user) }

  describe "#as_json" do
    context "when sender is a user" do
      subject(:result) { described_class.new(message).as_json }

      let(:message) { create(:support_message, ticket: ticket, sender: user, body: "User message body.") }


      it "includes all expected keys" do
        expect(result.keys).to contain_exactly(:id, :body, :from_admin, :sender, :created_at)
      end

      it "serializes the id" do
        expect(result[:id]).to eq(message.id)
      end

      it "serializes the body" do
        expect(result[:body]).to eq("User message body.")
      end

      it "sets from_admin to false" do
        expect(result[:from_admin]).to be false
      end

      it "serializes sender as the user display_name" do
        expect(result[:sender]).to eq(user.display_name)
      end

      it "serializes created_at as ISO 8601 string" do
        expect(result[:created_at]).to eq(message.created_at.iso8601)
      end
    end

    context "when sender is an admin" do
      subject(:result) { described_class.new(message).as_json }

      let(:message) { create(:support_message, :from_admin, ticket: ticket, body: "Admin reply.") }


      it "sets from_admin to true" do
        expect(result[:from_admin]).to be true
      end

      it "serializes sender as 'Support' (anonymized)" do
        expect(result[:sender]).to eq("Support")
      end

      it "serializes the body" do
        expect(result[:body]).to eq("Admin reply.")
      end
    end
  end

  describe ".many" do
    let(:user_message) { create(:support_message, ticket: ticket, sender: user, body: "First.") }
    let(:admin_message) { create(:support_message, :from_admin, ticket: ticket, body: "Second.") }

    it "returns an array of serialized message hashes" do
      result = described_class.many([ user_message, admin_message ])
      expect(result).to be_an(Array)
      expect(result.size).to eq(2)
      expect(result.first).to include(:id, :body, :from_admin)
    end

    it "returns an empty array for empty input" do
      expect(described_class.many([])).to eq([])
    end
  end

  describe "edge cases" do
    context "when user has no nickname" do
      let(:no_nick_user) { create(:user, nickname: nil) }
      let(:message) { create(:support_message, ticket: ticket, sender: no_nick_user, body: "Help") }

      it "uses abbreviated address as sender" do
        result = described_class.new(message).as_json
        expect(result[:sender]).to eq(no_nick_user.abbreviated_address)
      end
    end
  end
end
