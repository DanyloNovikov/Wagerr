# frozen_string_literal: true

module Starknet
  module U256
    module_function

    # Parse a u256 from an array of hex-string felts [low, high] as returned
    # by starkli's hex output.
    #
    # Each felt must be a hex string with "0x" prefix.  The high felt defaults
    # to "0x0" when absent (i.e. the value fits in 128 bits).
    #
    # Raises ArgumentError if felts is nil or empty, or if any element is not
    # a properly-prefixed hex string.
    def parse(felts)
      raise ArgumentError, "felts must be a non-empty array" if felts.nil? || felts.empty?

      low_str  = felts[0]
      high_str = felts[1] || "0x0"

      raise ArgumentError, "felt must be a hex string (got #{low_str.inspect})"  unless low_str.to_s.start_with?("0x")
      raise ArgumentError, "felt must be a hex string (got #{high_str.inspect})" unless high_str.to_s.start_with?("0x")

      low  = low_str.to_i(16)
      high = high_str.to_i(16)
      low + (high << 128)
    end

    # Convert a non-negative integer to a u256 tuple { low:, high: } suitable
    # for Starknet calldata.
    #
    # Raises ArgumentError for negative values.
    def from_integer(value)
      int = value.to_i
      raise ArgumentError, "value must be non-negative (got #{int})" if int.negative?

      low  = int & ((1 << 128) - 1)
      high = int >> 128
      { low: "0x#{low.to_s(16)}", high: "0x#{high.to_s(16)}" }
    end
  end
end
