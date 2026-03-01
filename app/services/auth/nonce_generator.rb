# frozen_string_literal: true

class Auth::NonceGenerator
  def initialize(starknet_address:)
    @starknet_address = starknet_address&.downcase
  end

  def call
    user = User.find_or_initialize_by(starknet_address: @starknet_address)
    user.nonce = SecureRandom.hex(32)
    user.save!
    { user: user, nonce_message: user.nonce_message }
  end
end
