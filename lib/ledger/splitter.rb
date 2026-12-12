# frozen_string_literal: true

module Ledger
  # Splits amounts so the parts always add back to the whole, to the minor unit.
  module Splitter
    module_function

    # Largest-remainder split into n parts. Leftover minor units go to the LAST
    # parts, so BHD 10.000 / 3 => 3.333, 3.333, 3.334.
    def split(money, parts)
      raise ArgumentError, "parts must be an Integer >= 1" unless parts.is_a?(Integer) && parts >= 1

      sign = money.negative? ? -1 : 1
      base, remainder = money.minor.abs.divmod(parts)
      Array.new(parts) do |i|
        extra = i >= parts - remainder ? 1 : 0
        Money.new(sign * (base + extra), money.currency)
      end
    end

    # Cumulative rounding. Takes exact minor-unit Rationals and returns Money
    # parts whose sum is exactly round(sum of exact parts). Each part is the
    # rounded running total minus what has been booked so far.
    def cumulative(exact_parts, currency)
      running = Rational(0)
      booked = 0
      exact_parts.map do |exact|
        running += exact
        target = Rounding.half_even(running)
        part = target - booked
        booked = target
        Money.new(part, currency)
      end
    end
  end
end
