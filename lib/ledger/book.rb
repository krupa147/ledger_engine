# frozen_string_literal: true

module Ledger
  # Append-only store of LedgerEntry records. There is no update or delete
  # method; a correction is always a new entry that points at the old one.
  #
  # Every balance is derived on two time axes:
  #   as_of    - value date: which days the money counts for
  #   known_by - booking day: what we had learned by then
  class Book
    def initialize
      @entries = []
    end

    def append(account:, amount:, value_date:, booking_day:, kind:, source:, reverses: nil, memo: nil)
      entry = LedgerEntry.new(
        id: format("L%03d", @entries.size + 1),
        account:, amount:, value_date:, booking_day:, kind:, source:, reverses:, memo:
      )
      @entries << entry
      entry
    end

    # A frozen copy: callers can read but never reach the internal array.
    def entries = @entries.dup.freeze
    def size = @entries.size

    def balance(account, as_of:, known_by:, except_kinds: [])
      currency = account.currency
      @entries
        .select do |e|
          e.account == account.id && e.value_date <= as_of && e.booking_day <= known_by &&
            !except_kinds.include?(e.kind)
        end
        .sum(Money.zero(currency), &:amount)
    end

    def where(**conditions)
      @entries.select { |e| conditions.all? { |field, value| e.public_send(field) == value } }
    end

    def find(id) = @entries.find { |e| e.id == id }
    def reversed?(entry_id) = @entries.any? { |e| e.kind == :reversal && e.reverses == entry_id }
  end
end
