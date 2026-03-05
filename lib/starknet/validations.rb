# frozen_string_literal: true

module Starknet
  module Validations
    module_function

    def valid_address?(addr)
      Starknet::Constants::STARKNET_ADDRESS_RE.match?(addr.to_s)
    end

    def valid_url?(url)
      Starknet::Constants::URL_RE.match?(url.to_s)
    end

    def valid_felt?(value)
      return false unless value.is_a?(String) && !value.empty?
      return false if value == "0" || value == "0x0" || value.match?(/\A0x0+\z/)

      value.match?(Starknet::Constants::FELT_HEX_RE) || value.match?(Starknet::Constants::FELT_DECIMAL_RE)
    end

    def validate_address!(addr, name, error_class: StandardError)
      return if valid_address?(addr)

      raise error_class, "Invalid Starknet address for #{name}: #{addr.inspect}"
    end

    def validate_url!(url, name, error_class: StandardError)
      return if valid_url?(url)

      raise error_class, "Invalid URL for #{name}: #{url.inspect}"
    end
  end
end
