# frozen_string_literal: true

module Ledger
  # Overdraft fees: at most one per account per value date, booked when that
  # day's closing ledger balance (value_date <= day, as known now) is negative.
  class FeePolicy
    Problem = Data.define(:code, :account, :day, :detail)

    def initialize(schedule:)
      @schedule = schedule # { "AED" => Money }
      @reported = {}
    end

    def fee_for(currency) = @schedule[currency.code]

    # Walks d = first_day..day in ascending order: a fee on day 2 lowers the
    # balance of day 3, so earlier days must be settled first.
    # Returns problems raised while closing (e.g. no fee configured).
    def run(account, book, first_day:, day:)
      (first_day..day).filter_map do |d|
        existing = book.where(account: account.id, kind: :fee, value_date: d).first
        existing ? waive_if_unjustified(account, book, existing, d, day) : assess(account, book, d, day)
      end
    end

    private

    # A fee whose trigger has gone (e.g. its debit was reversed) is offset by
    # a FEE_WAIVER entry. The FEE entry itself is never touched.
    def waive_if_unjustified(account, book, fee, d, day)
      return nil if book.where(kind: :fee_waiver, reverses: fee.id).any?

      without_fee = book.balance(account, as_of: d, known_by: day) - fee.amount
      return nil if without_fee.negative?

      book.append(account: account.id, amount: -fee.amount, value_date: d, booking_day: day, kind: :fee_waiver,
                  source: "WAIVER-#{account.id}-D#{d}", reverses: fee.id, memo: "fee for day #{d} no longer due")
      nil
    end

    def assess(account, book, d, day)
      return nil unless book.balance(account, as_of: d, known_by: day).negative?

      fee = fee_for(account.currency)
      unless fee
        key = [account.id, d]
        return nil if @reported[key]

        @reported[key] = true
        return Problem.new(code: :NO_FEE_CONFIGURED, account: account.id, day: d,
                           detail: "no overdraft fee defined for #{account.currency}")
      end

      book.append(account: account.id, amount: -fee, value_date: d, booking_day: day, kind: :fee,
                  source: "FEE-#{account.id}-D#{d}", memo: "overdraft fee for day #{d}")
      nil
    end
  end
end
