# frozen_string_literal: true

require "bigdecimal"
require "bigdecimal/util"

module TokenAmountFormatter
  module_function

  # Convert a wei integer (String or Integer) to a human-readable display string
  # with the token symbol appended.
  #
  # Uses BigDecimal for exact arithmetic — Float is not safe for 18-decimal
  # token amounts because values above ~10^15 wei lose precision.
  #
  # Options:
  #   decimals:             number of decimal places the token uses (default 18)
  #   symbol:               token symbol appended to the output (default "TOKEN")
  #   strip_trailing_zeros: remove insignificant trailing zeros (default true)
  #
  # Examples:
  #   display("1000000000000000000", symbol: "STRK")  # => "1 STRK"
  #   display("100000000000000000", symbol: "STRK")   # => "0.1 STRK"
  #   display("0")                                     # => "0 TOKEN"
  def display(amount_wei, decimals: 18, symbol: "TOKEN", strip_trailing_zeros: true)
    raw = amount_wei.to_s.to_d
    divisor = BigDecimal(10)**decimals
    human = raw / divisor

    formatted = if strip_trailing_zeros
                  strip_zeros(human)
    else
                  human.to_s("F")
    end

    "#{formatted} #{symbol}"
  end

  def strip_zeros(decimal)
    str = decimal.to_s("F")
    if str.include?(".")
      str = str.sub(/0+\z/, "").delete_suffix(".")
    end
    str
  end
  private :strip_zeros
end
