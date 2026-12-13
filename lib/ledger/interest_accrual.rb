# frozen_string_literal: true

module Ledger
  # Daily interest on positive closing ledger balances, simple (no compounding
  # inside the window), capitalized as one credit on the last day.
  #
  # The rounded daily accruals must sum exactly to the capitalized amount, so
  # they are produced with cumulative rounding (see Splitter.cumulative).
  class InterestAccrual
    Result = Data.define(:account, :days, :closes, :exact, :accruals, :entry) do
      def total = accruals.values.reduce(:+)
    end

    attr_reader :rate

    def initialize(rate:)
      @rate = Rational(rate)
    end

    # Uses the final view: balances as known on `day`, so back-valued
    # entries and their reversals are reflected.
    def capitalize(account, book, days:, day:)
      closes = days.to_h { |d| [d, book.balance(account, as_of: d, known_by: day)] }
      exact = closes.transform_values { |bal| bal.positive? ? bal.minor * rate : Rational(0) }
      parts = Splitter.cumulative(exact.values, account.currency)
      accruals = days.zip(parts).to_h
      total = parts.reduce(Money.zero(account.currency), :+)

      entry = unless total.zero?
                book.append(account: account.id, amount: total, value_date: day, booking_day: day, kind: :interest,
                            source: "INTEREST-#{account.id}", memo: "capitalized daily accruals, days #{days.first}-#{days.last}")
              end
      Result.new(account: account.id, days: days.to_a, closes:, exact:, accruals:, entry:)
    end
  end
end
