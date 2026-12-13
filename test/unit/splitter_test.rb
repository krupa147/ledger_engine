# frozen_string_literal: true

require_relative "../test_helper"

class SplitterTest < Minitest::Test
  include TestHelpers

  def test_splits_bhd_ten_into_three_parts_that_sum_exactly
    parts = Ledger::Splitter.split(bhd("10.000"), 3)
    assert_equal [bhd("3.333"), bhd("3.333"), bhd("3.334")], parts
    assert_equal bhd("10.000"), parts.reduce(:+)
  end

  def test_split_handles_negative_amounts
    parts = Ledger::Splitter.split(aed("-1.00"), 3)
    assert_equal [aed("-0.33"), aed("-0.33"), aed("-0.34")], parts
  end

  def test_split_with_no_remainder_is_equal
    assert_equal [aed("2.00")] * 3, Ledger::Splitter.split(aed("6.00"), 3)
  end

  def test_split_refuses_zero_parts
    assert_raises(ArgumentError) { Ledger::Splitter.split(aed("1.00"), 0) }
  end

  # 250.00, 250.00, 650.00, 465.00 x3 at 0.04%: exact minor units below.
  def test_cumulative_rounding_sums_to_rounded_exact_total
    exact = [10, 10, 26, Rational(186, 10), Rational(186, 10), Rational(186, 10)].map { Rational(_1) }
    parts = Ledger::Splitter.cumulative(exact, "AED")

    assert_equal %w[0.10 0.10 0.26 0.19 0.18 0.19], parts.map(&:to_s)
    assert_equal aed("1.02"), parts.reduce(:+)
  end

  def test_naive_per_day_rounding_would_give_one_point_zero_three
    exact = [10, 10, 26, Rational(186, 10), Rational(186, 10), Rational(186, 10)]
    naive = exact.sum { Ledger::Rounding.half_even(_1) }
    assert_equal 103, naive
  end
end
