# frozen_string_literal: true

class Auth::TokenDecoder
  def initialize(token:)
    @token = token
  end

  def call
    decoded = JWT.decode(@token, secret_key, true, algorithm: "HS256")
    decoded.first.symbolize_keys
  end

  private

  def secret_key
    Rails.application.secret_key_base
  end
end
