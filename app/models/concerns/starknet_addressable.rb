# frozen_string_literal: true

module StarknetAddressable
  extend ActiveSupport::Concern

  included do
    before_validation :downcase_starknet_address
    validates :starknet_address, presence: true,
      uniqueness: { case_sensitive: false },
      format: { with: Starknet::Constants::STARKNET_ADDRESS_RE, message: "must be a valid Starknet address (0x...)" }

    private

    def downcase_starknet_address
      self.starknet_address = starknet_address&.downcase
    end
  end
end
