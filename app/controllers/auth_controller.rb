# frozen_string_literal: true

class AuthController < ApplicationController
  skip_forgery_protection

  rescue_from Auth::SignatureVerifier::InvalidSignature do |e|
    Rails.logger.warn("[AuthController] Signature verification error: #{e.message}")
    render json: { error: "Invalid signature" }, status: :unauthorized
  end

  rescue_from ArgumentError do |_e|
    render json: { error: "Invalid request parameters" }, status: :unprocessable_entity
  end

  def nonce
    result = Auth::NonceGenerator.new(starknet_address: params[:starknet_address]).call
    render json: { nonce_message: result[:nonce_message], address: result[:user].starknet_address }
  end

  def verify
    user = User.find_by!(starknet_address: params[:starknet_address]&.downcase)

    if user.banned?
      return render json: { error: "Account suspended" }, status: :forbidden
    end

    verifier = Auth::SignatureVerifier.new(
      starknet_address: user.starknet_address,
      signature: params[:signature],
      expected_message: params[:message_hash],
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
      secure: Rails.env.production?,
      same_site: :strict,
      expires: 24.hours.from_now
    }

    render json: { token: token, user: UserSerializer.new(user).as_json }
  end

  def logout
    authenticate_user_from_token_if_present
    @current_jwt_user&.regenerate_nonce!
    cookies.delete(:jwt)
    head :no_content
  end

  private

  def authenticate_user_from_token_if_present
    token = request.headers["Authorization"]&.split(" ")&.last
    return unless token

    decoded = Auth::TokenDecoder.new(token: token).call
    @current_jwt_user = User.find_by(id: decoded[:user_id])
  rescue JWT::DecodeError, JWT::ExpiredSignature
    nil
  end
end
