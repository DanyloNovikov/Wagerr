# frozen_string_literal: true

class Auth::TokenDecoder
  def initialize(token:)
    @token = token
  end

  def call
    decoded = JWT.decode(@token, JwtSecret.key, true, algorithm: "HS256")
    decoded.first.symbolize_keys
  end
end
