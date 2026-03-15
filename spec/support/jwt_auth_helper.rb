# frozen_string_literal: true

module JwtAuthHelper
  def jwt_token_for(user)
    Auth::TokenIssuer.new(user: user).call
  end

  def auth_headers_for(user)
    { "Authorization" => "Bearer #{jwt_token_for(user)}" }
  end
end

RSpec.configure do |config|
  config.include JwtAuthHelper, type: :request
  config.include JwtAuthHelper, type: :channel
end
