# frozen_string_literal: true

module Ledger
  # The only rounding rule in the system. Input is an exact Rational count of
  # minor units; output is an Integer count of minor units.
  module Rounding
    HALF = Rational(1, 2)

    module_function

    # Banker's rounding: ties go to the even neighbour.
    def half_even(value)
      exact = Rational(value)
      floor = exact.floor
      diff = exact - floor
      return floor if diff < HALF
      return floor + 1 if diff > HALF

      floor.even? ? floor : floor + 1
    end
  end
end
