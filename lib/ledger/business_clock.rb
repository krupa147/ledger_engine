# frozen_string_literal: true

module Ledger
  # The business day only moves forward. Moving to a later day yields every
  # day being left, so each one is closed exactly once and in order.
  class BusinessClock
    attr_reader :today

    def initialize(first_day)
      @today = first_day
    end

    def advance_to(day)
      while @today < day
        yield @today
        @today += 1
      end
    end
  end
end
