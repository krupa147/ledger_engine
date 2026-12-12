# frozen_string_literal: true

module Ledger
  Warning = Data.define(:code, :event_id, :day, :detail)

  DaySnapshot = Data.define(:day, :balances, :postings, :auths, :errors, :warnings)

  # Replays an event stream in the order given and closes each business day.
  class Engine
    attr_reader :book, :auths, :window

    def initialize(accounts:, window:, fee_schedule:, daily_rate:)
      @accounts = accounts.to_h { [_1.id, _1] }
      @window = window
      @book = Book.new
      @auths = AuthorizationBook.new
      @processor = Processor.new(accounts: @accounts, book: @book, auths: @auths)
      @fees = FeePolicy.new(schedule: fee_schedule)
      @interest = InterestAccrual.new(rate: daily_rate)
      @warnings = []
      @close_problems = []
      @snapshots = []
      @interest_results = {}
      book_openings
    end

    def run(events)
      clock = BusinessClock.new(window.first)
      events.each do |event|
        if event.day > window.last
          @processor.reject_event(event, clock.today, :OUTSIDE_WINDOW, "day #{event.day}")
          next
        end

        clock.advance_to(event.day) { close(_1) }
        if event.day < clock.today
          @warnings << Warning.new(code: :LATE_EVENT, event_id: event.id, day: clock.today,
                                   detail: "dated day #{event.day}, arrived after day #{event.day} was closed; booked on day #{clock.today}")
        end
        @processor.process(event, clock.today)
      end
      clock.advance_to(window.last + 1) { close(_1) }
      Report.new(accounts: @accounts.values, window:, book: @book, auths: @auths, outcomes: @processor.outcomes,
                 snapshots: @snapshots.freeze, interest: @interest_results.freeze, daily_rate: @interest.rate)
    end

    private

    def book_openings
      @accounts.each_value do |acc|
        next if acc.opening.zero?

        @book.append(account: acc.id, amount: acc.opening, value_date: window.first - 1, booking_day: window.first - 1,
                     kind: :opening, source: "OPENING-#{acc.id}")
      end
    end

    # End of day: fee pass (assess, then waive) for every account, interest
    # on the last day, then the snapshot.
    def close(day)
      @accounts.each_value do |acc|
        @close_problems.concat(@fees.run(acc, @book, first_day: window.first, day:).map { [day, _1] })
      end
      if day == window.last
        @accounts.each_value do |acc|
          @interest_results[acc.id] = @interest.capitalize(acc, @book, days: window, day:)
        end
      end
      @snapshots << snapshot(day)
    end

    def snapshot(day)
      balances = @accounts.values.to_h do |acc|
        ledger = @book.balance(acc, as_of: day, known_by: day)
        holds = @auths.active_holds(acc, known_by: day)
        [acc.id, { ledger:, holds:, available: ledger - holds }]
      end
      postings = @book.entries.select { _1.booking_day == day && %i[fee fee_waiver interest].include?(_1.kind) }
      auths = @auths.auth_ids(known_by: day).to_h { |id| [id, @auths.history(id, known_by: day).last] }
      errors = @processor.outcomes.select { _1.booking_day == day && _1.rejected? }.map do |o|
        "#{o.event_id} rejected: #{o.reason}#{" (#{o.detail})" if o.detail}"
      end
      errors += @close_problems.select { _1.first == day }.map { |_, p| "#{p.code}: #{p.account} day #{p.day}, #{p.detail}" }
      warnings = @warnings.select { _1.day == day }.map { "#{_1.code} #{_1.event_id}: #{_1.detail}" }
      DaySnapshot.new(day:, balances:, postings:, auths:, errors:, warnings:)
    end
  end

  # Read-only result of a replay.
  class Report
    attr_reader :accounts, :window, :book, :auths, :outcomes, :snapshots, :interest, :daily_rate

    def initialize(accounts:, window:, book:, auths:, outcomes:, snapshots:, interest:, daily_rate:)
      @accounts = accounts
      @window = window
      @book = book
      @auths = auths
      @outcomes = outcomes
      @snapshots = snapshots
      @interest = interest
      @daily_rate = daily_rate
    end

    def account(id) = accounts.find { _1.id == id }
    def snapshot(day) = snapshots.find { _1.day == day }
    def outcome(event_id) = outcomes.find { _1.event_id == event_id }

    # Closing balance for a value date as known at the end of the window,
    # before the capitalization credit.
    def final_close(account_id, day) = interest.fetch(account_id).closes.fetch(day)
    def interest_accruals(account_id) = interest.fetch(account_id).accruals
  end
end
