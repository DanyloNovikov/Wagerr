# frozen_string_literal: true

class Auth::TokenIssuer
  EXPIRY = 24.hours

  def initialize(user:)
    @user = user
  end

  def call
    payload = {
      user_id: @user.id,
      nonce_sig: Digest::SHA256.hexdigest(@user.nonce)[0, 16],
      exp: EXPIRY.from_now.to_i,
      iat: Time.current.to_i
    }
    JWT.encode(payload, JwtSecret.key, "HS256")
  end
end
