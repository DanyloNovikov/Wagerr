# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::TokenDecoder do
  let(:user) { create(:user) }

  let(:valid_token) { Auth::TokenIssuer.new(user: user).call }

  describe "#call" do
    context "with a valid token" do
      subject(:payload) { described_class.new(token: valid_token).call }

      it "returns a Hash with symbol keys" do
        expect(payload).to be_a(Hash)
        expect(payload.keys).to all(be_a(Symbol))
      end

      it "extracts user_id" do
        expect(payload[:user_id]).to eq(user.id)
      end

      it "extracts starknet_address" do
        expect(payload[:starknet_address]).to eq(user.starknet_address)
      end

      it "includes exp claim" do
        expect(payload[:exp]).to be_an(Integer)
      end

      it "includes iat claim" do
        expect(payload[:iat]).to be_an(Integer)
      end
    end

    context "with an expired token" do
      it "raises JWT::ExpiredSignature" do
        expired_token = nil

        freeze_time do
          expired_token = Auth::TokenIssuer.new(user: user).call
        end

        travel_to(25.hours.from_now) do
          expect {
            described_class.new(token: expired_token).call
          }.to raise_error(JWT::ExpiredSignature)
        end
      end
    end

    context "with a malformed token" do
      it "raises JWT::DecodeError for a random string" do
        expect {
          described_class.new(token: "not.a.token").call
        }.to raise_error(JWT::DecodeError)
      end

      it "raises JWT::DecodeError for a single-segment string" do
        expect {
          described_class.new(token: "onlyone").call
        }.to raise_error(JWT::DecodeError)
      end

      it "raises JWT::DecodeError for an empty string" do
        expect {
          described_class.new(token: "").call
        }.to raise_error(JWT::DecodeError)
      end
    end

    context "with a tampered token" do
      it "raises JWT::VerificationError when the signature is altered" do
        header, payload_b64, _sig = valid_token.split(".")
        tampered = "#{header}.#{payload_b64}.invalidsignatureXXXXXXXXXXXX"

        expect {
          described_class.new(token: tampered).call
        }.to raise_error(JWT::VerificationError)
      end

      it "raises JWT::VerificationError when the payload is altered" do
        bad_payload = { user_id: 0, starknet_address: "0x0", exp: 1.day.from_now.to_i, iat: Time.current.to_i }
        tampered    = JWT.encode(bad_payload, "wrong-secret", "HS256")

        expect {
          described_class.new(token: tampered).call
        }.to raise_error(JWT::VerificationError)
      end
    end

    context "with nil token" do
      it "raises JWT::DecodeError" do
        expect {
          described_class.new(token: nil).call
        }.to raise_error(JWT::DecodeError)
      end
    end

    context "token just before expiry" do
      it "is still valid at 23 hours" do
        token = nil
        freeze_time { token = Auth::TokenIssuer.new(user: user).call }

        travel_to(23.hours.from_now) do
          payload = described_class.new(token: token).call
          expect(payload[:user_id]).to eq(user.id)
        end
      end
    end

    context "round-trip with TokenIssuer" do
      it "decodes back to the same user_id and address" do
        token = Auth::TokenIssuer.new(user: user).call
        payload = described_class.new(token: token).call

        expect(payload[:user_id]).to eq(user.id)
        expect(payload[:starknet_address]).to eq(user.starknet_address)
      end
    end
  end
end
