# frozen_string_literal: true

class AuthController < ApplicationController
  skip_forgery_protection

  def nonce
    result = Auth::NonceGenerator.new(starknet_address: params[:starknet_address]).call
    render json: { nonce_message: result[:nonce_message], address: result[:user].starknet_address }
  end

  def verify
    user = User.find_by!(starknet_address: params[:starknet_address]&.downcase)

    verifier = Auth::SignatureVerifier.new(
      starknet_address: user.starknet_address,
      signature: params[:signature],
      expected_message: user.nonce_message
    )

    unless verifier.call
      return render json: { error: "Invalid signature" }, status: :unauthorized
    end

    user.regenerate_nonce!
    token = Auth::TokenIssuer.new(user: user).call

    render json: { token: token, user: UserSerializer.new(user).as_json }
  end
end
