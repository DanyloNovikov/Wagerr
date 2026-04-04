# frozen_string_literal: true

require "rails_helper"

RSpec.describe Auth::TokenIssuer do
  let(:user) { create(:user) }

  describe "#call" do
    subject(:token) { described_class.new(user: user).call }

    it "returns a JWT string" do
      expect(token).to be_a(String)
    end

    it "produces a three-segment JWT (header.payload.signature)" do
      expect(token.split(".").length).to eq(3)
    end

    describe "payload structure" do
      subject(:payload) do
        JWT.decode(token, JwtSecret.key, true, algorithm: "HS256").first.symbolize_keys
      end

      it "encodes user_id" do
        expect(payload[:user_id]).to eq(user.id)
      end

      it "encodes nonce_sig" do
        expected_sig = Digest::SHA256.hexdigest(user.nonce)[0, 16]
        expect(payload[:nonce_sig]).to eq(expected_sig)
      end

      it "includes exp claim" do
        expect(payload[:exp]).to be_an(Integer)
      end

      it "includes iat claim" do
        expect(payload[:iat]).to be_an(Integer)
      end

      it "sets iat to approximately the current time" do
        freeze_time do
          issued_token   = described_class.new(user: user).call
          decoded        = JWT.decode(issued_token, JwtSecret.key, true, algorithm: "HS256").first
          expect(decoded["iat"]).to eq(Time.current.to_i)
        end
      end
    end

    describe "expiry timing" do
      it "sets exp to 24 hours from now" do
        freeze_time do
          issued_token = described_class.new(user: user).call
          decoded      = JWT.decode(issued_token, JwtSecret.key, true, algorithm: "HS256").first
          expected_exp = 24.hours.from_now.to_i

          expect(decoded["exp"]).to eq(expected_exp)
        end
      end

      it "produces an expired token after 24 hours have elapsed" do
        issued_token = nil

        freeze_time do
          issued_token = described_class.new(user: user).call
        end

        travel_to(25.hours.from_now) do
          expect {
            JWT.decode(issued_token, JwtSecret.key, true, algorithm: "HS256")
          }.to raise_error(JWT::ExpiredSignature)
        end
      end
    end

    describe "JWT decode roundtrip" do
      it "can be decoded with Auth::TokenDecoder" do
        decoded = Auth::TokenDecoder.new(token: token).call

        expect(decoded[:user_id]).to eq(user.id)
        expect(decoded[:nonce_sig]).to be_present
      end
    end

    it "uses HS256 algorithm" do
      header_b64 = token.split(".").first
      padding    = "=" * ((4 - header_b64.length % 4) % 4)
      header     = JSON.parse(Base64.urlsafe_decode64(header_b64 + padding))

      expect(header["alg"]).to eq("HS256")
    end

    it "has EXPIRY constant of 24 hours" do
      expect(described_class::EXPIRY).to eq(24.hours)
    end

    it "produces different tokens for different users" do
      user2 = create(:user)
      token2 = described_class.new(user: user2).call
      expect(token).not_to eq(token2)
    end

    it "produces different tokens for the same user at different times" do
      token1 = nil
      token2 = nil
      freeze_time { token1 = described_class.new(user: user).call }
      travel_to(1.second.from_now) { token2 = described_class.new(user: user).call }
      expect(token1).not_to eq(token2)
    end
  end
end
