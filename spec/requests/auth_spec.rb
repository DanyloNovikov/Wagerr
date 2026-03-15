# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Auth", type: :request do
  describe "POST /auth/nonce" do
    it "returns nonce for new address" do
      post auth_nonce_path, params: { starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["nonce_message"]).to start_with("starkzeal:")
      expect(json["address"]).to be_present
    end

    it "creates user on first call" do
      expect {
        post auth_nonce_path, params: { starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }, as: :json
      }.to change(User, :count).by(1)
    end
  end

  describe "POST /auth/verify" do
    let(:user) { create(:user) }

    it "returns JWT on valid signature" do
      post auth_verify_path, params: {
        starknet_address: user.starknet_address,
        signature: [ "0x1234", "0x5678" ]
      }, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["token"]).to be_present
      expect(json["user"]["id"]).to eq(user.id)
    end

    it "returns 401 when signature is invalid" do
      allow_any_instance_of(Auth::SignatureVerifier).to receive(:call).and_return(false) # rubocop:disable RSpec/AnyInstance

      post auth_verify_path, params: {
        starknet_address: user.starknet_address,
        signature: [ "0x0000", "0x0000" ]
      }, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(response.parsed_body["error"]).to eq("Invalid signature")
    end

    it "returns 404 for unknown address" do
      post auth_verify_path, params: {
        starknet_address: "0x0000000000000000000000000000000000000000000000000000000000000999",
        signature: [ "0x1234", "0x5678" ]
      }, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end
end
