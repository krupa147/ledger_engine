# frozen_string_literal: true

module Ledger
  class CurrencyMismatch < StandardError; end
  class PrecisionError < StandardError; end

  # An Integer number of minor units in one currency. No floats anywhere.
  class Money
    include Comparable

    attr_reader :minor, :currency

    def initialize(minor, currency)
      raise ArgumentError, "minor units must be an Integer, got #{minor.inspect}" unless minor.is_a?(Integer)

      @minor = minor
      @currency = Currency.fetch(currency)
      freeze
    end

    def self.zero(currency) = new(0, currency)

    # Parses "1,200.00" exactly. Refuses more decimals than the currency has,
    # so "3.3334" BHD is an error, never a silent rounding.
    def self.parse(text, currency)
      cur = Currency.fetch(currency)
      match = /\A(-)?(\d+)(?:\.(\d+))?\z/.match(text.to_s.delete(",").strip)
      raise ArgumentError, "not an amount: #{text.inspect}" unless match

      sign, whole, frac = match.captures
      frac = frac.to_s
      if frac.length > cur.exponent
        raise PrecisionError, "#{text} has more than #{cur.exponent} decimals for #{cur}"
      end

      padded = frac.ljust(cur.exponent, "0")
      minor = (Integer(whole, 10) * cur.scale) + (padded.empty? ? 0 : Integer(padded, 10))
      new(sign ? -minor : minor, cur)
    end

    # Rounds an exact Rational number of minor units, half-even.
    def self.from_exact_minor(exact, currency) = new(Rounding.half_even(exact), currency)

    def +(other) = Money.new(minor + same!(other).minor, currency)
    def -(other) = Money.new(minor - same!(other).minor, currency)
    def -@ = Money.new(-minor, currency)
    def abs = Money.new(minor.abs, currency)

    def <=>(other)
      return nil unless other.is_a?(Money) && other.currency == currency

      minor <=> other.minor
    end

    def ==(other) = other.is_a?(Money) && other.currency == currency && other.minor == minor
    alias eql? ==
    def hash = [minor, currency.code].hash

    def negative? = minor.negative?
    def positive? = minor.positive?
    def zero? = minor.zero?

    def to_s
      whole, frac = minor.abs.divmod(currency.scale)
      body = currency.exponent.zero? ? whole.to_s : "#{whole}.#{frac.to_s.rjust(currency.exponent, '0')}"
      minor.negative? ? "-#{body}" : body
    end

    def format = "#{currency} #{self}"
    def inspect = "#<Money #{format}>"

    private

    def same!(other)
      unless other.is_a?(Money) && other.currency == currency
        raise CurrencyMismatch, "cannot combine #{currency} with #{other.inspect}"
      end

      other
    end
  end
end
