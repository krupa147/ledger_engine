# frozen_string_literal: true

module Ledger
  # Every constant in one place. NUMBERS.md explains each value.
  module Config
    WINDOW = (1..6).freeze
    DAILY_RATE = Rational(4, 10_000) # 0.04% per day, exact
    FEE_SCHEDULE = {
      "AED" => Money.new(2_500, "AED") # AED 25.00; BHD intentionally absent (no FX rate given)
    }.freeze

    def self.engine(accounts)
      Engine.new(accounts:, window: WINDOW, fee_schedule: FEE_SCHEDULE, daily_rate: DAILY_RATE)
    end
  end
end
