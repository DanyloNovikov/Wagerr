# frozen_string_literal: true

require "rails_helper"

RSpec.describe Oracle::PayloadBuilder do
  let(:winner)  { create(:user) }
  let(:record)  { create(:match, :matched, winner: winner, contract_match_id: "42") }

  describe "#call" do
    subject(:payload) { described_class.new(match: record, action: :settle).call }

    it "returns a Hash" do
      expect(payload).to be_a(Hash)
    end

    describe "match_id field" do
      it "uses contract_match_id when present" do
        expect(payload[:match_id]).to eq("42")
      end

      it "falls back to match#id.to_s when contract_match_id is blank" do
        record.update_column(:contract_match_id, nil)
        fallback = described_class.new(match: record, action: :settle).call

        expect(fallback[:match_id]).to eq(record.id.to_s)
      end
    end

    describe "winner_address field" do
      it "is the winner's starknet_address" do
        expect(payload[:winner_address]).to eq(winner.starknet_address)
      end

      it "is nil when the match has no winner" do
        record.update_column(:winner_id, nil)
        no_winner = described_class.new(match: record, action: :settle).call

        expect(no_winner[:winner_address]).to be_nil
      end
    end

    describe "wager_amount field" do
      it "equals the match's wager_amount_wei" do
        expect(payload[:wager_amount]).to eq(record.wager_amount_wei)
      end
    end

    describe "commission_rate field" do
      it "is a String representation of the commission_rate" do
        expect(payload[:commission_rate]).to eq(record.commission_rate.to_s)
      end
    end

    describe "action field" do
      it "stringifies the action symbol" do
        expect(payload[:action]).to eq("settle")
      end

      it "stringifies a :refund action" do
        refund_payload = described_class.new(match: record, action: :refund).call

        expect(refund_payload[:action]).to eq("refund")
      end
    end

    describe "timestamp field" do
      it "is an Integer" do
        expect(payload[:timestamp]).to be_an(Integer)
      end

      it "is approximately Time.current.to_i" do
        freeze_time do
          frozen_payload = described_class.new(match: record, action: :settle).call

          expect(frozen_payload[:timestamp]).to eq(Time.current.to_i)
        end
      end
    end

    it "contains exactly the expected keys" do
      expect(payload.keys).to match_array(%i[match_id winner_address wager_amount commission_rate action timestamp])
    end
  end
end
