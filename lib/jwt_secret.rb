# frozen_string_literal: true

module JwtSecret
  module_function

  def key
    Rails.application.secret_key_base
  end
end
