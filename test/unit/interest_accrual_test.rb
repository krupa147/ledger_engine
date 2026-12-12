# frozen_string_literal: true

require_relative "../test_helper"

class InterestAccrualTest < Minitest::Test
  include TestHelpers

  def setup
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
    @book = Ledger::Book.new
    @interest = Ledger::InterestAccrual.new(rate: Rational(4, 10_000))
  end

  def post(amount, value_date) = @book.append(account: "ACC-T", amount: aed(amount), value_date:, booking_day: 1, kind: :credit, source: "T")

  def test_capitalized_total_equals_sum_of_rounded_dailies
    post("250.00", 1)
    post("400.00", 3)
    post("-185.00", 4)
    result = @interest.capitalize(@acc, @book, days: 1..6, day: 6)

    assert_equal aed("1.02"), result.entry.amount
    assert_equal result.entry.amount, result.total
  end

  def test_no_interest_on_zero_or_negative_days
    post("-10.00", 1)
    post("10.00", 2)
    result = @interest.capitalize(@acc, @book, days: 1..3, day: 3)
    assert result.accruals.values.all?(&:zero?)
    assert_nil result.entry
  end

  def test_interest_is_simple_not_compounded
    post("1000.00", 1)
    result = @interest.capitalize(@acc, @book, days: 1..2, day: 2)
    assert_equal [aed("0.40"), aed("0.40")], result.accruals.values
  end
end
