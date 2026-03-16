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

    it "does not create a duplicate user on second call" do
      post auth_nonce_path, params: { starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }, as: :json
      expect {
        post auth_nonce_path, params: { starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }, as: :json
      }.not_to change(User, :count)
    end

    it "downcases the address" do
      post auth_nonce_path, params: { starknet_address: "0x049D36570D4E46F48E99674BD3FCC84644DDD6B96F7C741B1562B82F9E004DC7" }, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["address"]).to eq("0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
    end

    it "returns 422 when address is blank" do
      post auth_nonce_path, params: { starknet_address: "" }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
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

    it "sets an encrypted JWT cookie on success" do
      post auth_verify_path, params: {
        starknet_address: user.starknet_address,
        signature: [ "0x1234", "0x5678" ]
      }, as: :json

      expect(response.cookies["jwt"]).to be_present
    end

    it "regenerates the user nonce after successful verify" do
      old_nonce = user.nonce
      post auth_verify_path, params: {
        starknet_address: user.starknet_address,
        signature: [ "0x1234", "0x5678" ]
      }, as: :json

      expect(user.reload.nonce).not_to eq(old_nonce)
    end

    it "finds user case-insensitively" do
      post auth_verify_path, params: {
        starknet_address: user.starknet_address.upcase,
        signature: [ "0x1234", "0x5678" ]
      }, as: :json

      expect(response).to have_http_status(:ok)
    end
  end

  describe "DELETE /auth/logout" do
    it "returns 204 no content" do
      delete auth_logout_path, as: :json
      expect(response).to have_http_status(:no_content)
    end

    it "clears the jwt cookie" do
      user = create(:user)
      post auth_verify_path, params: {
        starknet_address: user.starknet_address,
        signature: [ "0x1234", "0x5678" ]
      }, as: :json
      expect(response.cookies["jwt"]).to be_present

      delete auth_logout_path, as: :json
      expect(response.cookies["jwt"]).to be_nil
    end
  end
end
