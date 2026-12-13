# frozen_string_literal: true

module Ledger
  # Records are Ruby Data objects: immutable, with no setters.

  Account = Data.define(:id, :currency, :opening) do
    def initialize(id:, currency:, opening: nil)
      cur = Currency.fetch(currency)
      super(id: id.dup.freeze, currency: cur, opening: opening || Money.zero(cur))
    end
  end

  # One input record from the stream. `day` is the booking day it claims.
  Event = Data.define(:id, :day, :type, :account, :attrs) do
    def initialize(id:, day:, type:, account:, attrs: {})
      super(id: id.dup.freeze, day: Integer(day), type: type.to_sym, account: account.dup.freeze, attrs: attrs.dup.freeze)
    end

    def [](key) = attrs[key]
  end

  # status: :accepted, :declined (an authorization refused), :rejected (an error)
  EventOutcome = Data.define(:event_id, :status, :reason, :booking_day, :detail) do
    def rejected? = status == :rejected
  end

  # kind: :opening, :credit, :debit, :settlement, :reversal, :fee, :fee_waiver, :interest
  #   value_date  - the day the money counts for
  #   booking_day - the day the ledger learned about it
  #   reverses    - id of the entry this one offsets (reversals, fee waivers)
  LedgerEntry = Data.define(:id, :account, :amount, :value_date, :booking_day, :kind, :source, :reverses, :memo)

  # One step in an authorization's life. Its state is the latest transition.
  # state: :active (hold placed), :declined, :settled
  AuthTransition = Data.define(:auth_id, :account, :state, :amount, :booking_day, :source, :detail)
end
