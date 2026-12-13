# frozen_string_literal: true

module Ledger
  # Applies one event on a given booking day. Every event ends with exactly
  # one EventOutcome: accepted, declined (authorization refused) or rejected.
  class Processor
    AMOUNT_TYPES = %i[credit debit authorization settlement].freeze
    REVERSIBLE_KINDS = %i[credit debit settlement].freeze

    attr_reader :outcomes

    def initialize(accounts:, book:, auths:)
      @accounts = accounts
      @book = book
      @auths = auths
      @outcomes = []
    end

    def process(event, booking_day)
      account = @accounts[event.account]
      return reject(event, booking_day, :UNKNOWN_ACCOUNT, event.account) unless account

      if AMOUNT_TYPES.include?(event.type)
        problem = amount_problem(event, account)
        return reject(event, booking_day, *problem) if problem
      end

      handler = :"handle_#{event.type}"
      return reject(event, booking_day, :UNKNOWN_EVENT_TYPE, event.type.to_s) unless respond_to?(handler, true)

      send(handler, event, account, booking_day)
    end

    # Used by the engine for events it refuses before dispatch.
    def reject_event(event, booking_day, reason, detail = nil) = reject(event, booking_day, reason, detail)

    private

    def amount_problem(event, account)
      amount = event[:amount]
      return [:INVALID_AMOUNT, "missing amount"] unless amount.is_a?(Money)
      return [:CURRENCY_MISMATCH, "#{amount.currency} on #{account.currency} account"] unless amount.currency == account.currency
      return [:INVALID_AMOUNT, "amount must be positive"] unless amount.positive?

      nil
    end

    def handle_credit(event, account, booking_day)
      count = event[:instalments] || 1
      parts = Splitter.split(event[:amount], count)
      parts.each_with_index do |part, i|
        @book.append(account: account.id, amount: part, value_date: event[:value_date], booking_day:,
                     kind: :credit, source: event.id, memo: count > 1 ? "instalment #{i + 1}/#{count}" : nil)
      end
      accept(event, booking_day, count > 1 ? "#{count} instalments: #{parts.join(', ')}" : nil)
    end

    def handle_debit(event, account, booking_day)
      @book.append(account: account.id, amount: -event[:amount], value_date: event[:value_date], booking_day:,
                   kind: :debit, source: event.id)
      accept(event, booking_day)
    end

    # Approved only if ledger - active holds - this hold stays >= 0, using what
    # is known right now. The decision is never revisited later.
    def handle_authorization(event, account, booking_day)
      auth_id = event[:auth_id]
      return reject(event, booking_day, :DUPLICATE_AUTHORIZATION, auth_id) if @auths.known?(auth_id)

      ledger = @book.balance(account, as_of: booking_day, known_by: booking_day)
      available = ledger - @auths.active_holds(account, known_by: booking_day)
      approved = !(available - event[:amount]).negative?
      detail = "available #{available} before hold #{event[:amount]}"
      @auths.record(auth_id:, account: account.id, state: approved ? :active : :declined,
                    amount: event[:amount], booking_day:, source: event.id, detail:)
      record(event, booking_day, approved ? :accepted : :declined,
             approved ? nil : :INSUFFICIENT_AVAILABLE_BALANCE, "#{auth_id}: #{detail}")
    end

    # Needs an ACTIVE authorization in the authorization book (authorizations
    # are never ledger entries). Single capture: the unused hold is released.
    def handle_settlement(event, account, booking_day)
      auth_id = event[:auth_id]
      state = @auths.state(auth_id)
      return reject(event, booking_day, :UNKNOWN_AUTHORIZATION, auth_id) if state.nil?
      return reject(event, booking_day, :AUTHORIZATION_NOT_ACTIVE, "#{auth_id} is #{state}") unless state == :active
      if @auths.history(auth_id).first.account != account.id
        return reject(event, booking_day, :ACCOUNT_MISMATCH, auth_id)
      end

      hold = @auths.hold_amount(auth_id)
      amount = event[:amount]
      return reject(event, booking_day, :SETTLEMENT_EXCEEDS_HOLD, "#{amount} > #{hold}") if amount > hold

      @book.append(account: account.id, amount: -amount, value_date: event[:value_date], booking_day:,
                   kind: :settlement, source: event.id, memo: auth_id)
      released = hold - amount
      @auths.record(auth_id:, account: account.id, state: :settled, amount:, booking_day:,
                    source: event.id, detail: "settled #{amount}, released #{released}")
      accept(event, booking_day, "#{auth_id} settled #{amount}, released #{released}")
    end

    def handle_reversal(event, account, booking_day)
      target = event[:reverses]
      sources = @book.where(source: target)
      if sources.any? { |e| e.kind == :reversal }
        return reject(event, booking_day, :CANNOT_REVERSE_A_REVERSAL, target)
      end

      targets = sources.select { |e| REVERSIBLE_KINDS.include?(e.kind) }
      return reject(event, booking_day, :REVERSAL_TARGET_NOT_FOUND, target) if targets.empty?
      return reject(event, booking_day, :ACCOUNT_MISMATCH, target) if targets.any? { |e| e.account != account.id }
      return reject(event, booking_day, :ALREADY_REVERSED, target) if targets.any? { |e| @book.reversed?(e.id) }
      if event[:value_date] && targets.any? { |e| e.value_date != event[:value_date] }
        return reject(event, booking_day, :VALUE_DATE_MISMATCH, target)
      end

      targets.each do |e|
        @book.append(account: account.id, amount: -e.amount, value_date: e.value_date, booking_day:,
                     kind: :reversal, source: event.id, reverses: e.id)
      end
      accept(event, booking_day, "reverses #{target}")
    end

    def accept(event, booking_day, detail = nil) = record(event, booking_day, :accepted, nil, detail)
    def reject(event, booking_day, reason, detail = nil) = record(event, booking_day, :rejected, reason, detail)

    def record(event, booking_day, status, reason, detail)
      outcome = EventOutcome.new(event_id: event.id, status:, reason:, booking_day:, detail:)
      @outcomes << outcome
      outcome
    end
  end
end
