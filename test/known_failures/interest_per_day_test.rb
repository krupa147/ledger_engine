# frozen_string_literal: true

require_relative "../test_helper"
require "data/event_stream"

# EXPECTED TO FAIL. This test is kept in the suite on purpose: it fails
# against my own design, and the failure is the point.
#
# Run it alone:  ruby test/known_failures/interest_per_day_test.rb
# Skip it:       GREEN=1 ruby test/run_all.rb
class InterestPerDayKnownFailureTest < Minitest::Test
  def test_each_booked_daily_accrual_equals_that_days_own_rounded_interest
    report = EventStream.replay
    accruals = report.interest_accruals("ACC-001") # value date => Money

    accruals.each do |day, booked|
      exact = report.final_close("ACC-001", day).minor * report.daily_rate
      own = Ledger::Money.from_exact_minor(exact, "AED")

      # FAILS on day 5: booked 0.18, own rounding 0.19.
      #
      # WHAT IT REVEALS
      # 1. Days 4, 5 and 6 all close at 465.00, exact accrual 0.186 each.
      #    Rounded one by one they give 0.19 x 3, and the six days sum to
      #    1.03. The exact total is 1.018, which rounds to 1.02.
      # 2. The spec requires rounded dailies to sum EXACTLY to the
      #    capitalized total. I chose cumulative rounding (round the running
      #    total, book the difference) so the total is the honest 1.02.
      # 3. The price: one day's accrual differs from its own rounding by a
      #    minor unit. A customer checking day 5 by hand sees it 0.01 "wrong".
      # 4. The day that absorbs the difference is wherever the running total
      #    crosses a rounding boundary; I do not choose it. If the business
      #    wants per-day accuracy instead, the capitalized total must become
      #    1.03, i.e. the bank overpays 0.012 versus the exact rate.
      # Both properties cannot hold at once; this test documents which one
      # the design gives up.
      assert_equal own, booked, "day #{day}: booked #{booked}, own rounding #{own}"
    end
  end
end
