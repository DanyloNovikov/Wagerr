# frozen_string_literal: true

class Auth::NonceGenerator
  def initialize(starknet_address:)
    @starknet_address = starknet_address&.downcase
  end

  def call
    unless @starknet_address.present? && @starknet_address.match?(/\A0x[0-9a-fA-F]{1,64}\z/)
      raise ArgumentError, "Invalid Starknet address format"
    end

    user = User.find_or_initialize_by(starknet_address: @starknet_address)
    user.nonce = SecureRandom.hex(32)
    user.save!
    { user: user, nonce_message: user.nonce_message }
  end
end
