# frozen_string_literal: true

module StarknetAddressable
  extend ActiveSupport::Concern

  STARKNET_ADDRESS_FORMAT = /\A0x[0-9a-fA-F]{1,64}\z/

  included do
    before_validation :downcase_starknet_address
    validates :starknet_address, presence: true,
      uniqueness: { case_sensitive: false },
      format: { with: STARKNET_ADDRESS_FORMAT, message: "must be a valid Starknet address (0x...)" }

    private

    def downcase_starknet_address
      self.starknet_address = starknet_address&.downcase
    end
  end
end
