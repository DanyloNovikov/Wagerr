# frozen_string_literal: true

class AuthController < ApplicationController
  skip_forgery_protection

  rescue_from Auth::SignatureVerifier::InvalidSignature do |e|
    Rails.logger.warn("[AuthController] Signature verification error: #{e.message}")
    render json: { error: "Invalid signature" }, status: :unauthorized
  end

  def nonce
    result = Auth::NonceGenerator.new(starknet_address: params[:starknet_address]).call
    render json: { nonce_message: result[:nonce_message], address: result[:user].starknet_address }
  end

  def verify
    user = User.find_by!(starknet_address: params[:starknet_address]&.downcase)

    verifier = Auth::SignatureVerifier.new(
      starknet_address: user.starknet_address,
      signature: params[:signature],
      expected_message: user.nonce_message,
      message_hash: params[:message_hash]
    )

    unless verifier.call
      return render json: { error: "Invalid signature" }, status: :unauthorized
    end

    user.regenerate_nonce!
    token = Auth::TokenIssuer.new(user: user).call

    cookies.encrypted[:jwt] = {
      value: token,
      httponly: true,
      same_site: :lax,
      expires: 24.hours.from_now
    }

    render json: { token: token, user: UserSerializer.new(user).as_json }
  end

  def logout
    cookies.delete(:jwt)
    head :no_content
  end
end
