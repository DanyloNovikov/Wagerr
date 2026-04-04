# frozen_string_literal: true

module JwtSecret
  module_function

  def key
    Rails.application.key_generator.generate_key("wagerr_jwt_signing", 32)
  end
end
