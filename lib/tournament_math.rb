# frozen_string_literal: true

module TournamentMath
  module_function

  # Returns the smallest power of 2 that is >= n.
  #
  # Edge cases:
  #   next_power_of_2(0)  => 1  (treat 0 participants as needing a 1-slot bracket)
  #   next_power_of_2(1)  => 1
  #   next_power_of_2(2)  => 2
  #   next_power_of_2(3)  => 4
  #   next_power_of_2(4)  => 4
  #   next_power_of_2(5)  => 8
  #
  # Callers must guard against n <= 1 before passing to Math.log2.
  def next_power_of_2(n)
    return 1 if n <= 1
    return n if (n & (n - 1)).zero?

    1 << Math.log2(n).ceil
  end
end
