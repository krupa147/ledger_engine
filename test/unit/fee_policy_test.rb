# frozen_string_literal: true

require_relative "../test_helper"

class FeePolicyTest < Minitest::Test
  include TestHelpers

  def setup
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
    @book = Ledger::Book.new
    @fees = Ledger::FeePolicy.new(schedule: { "AED" => aed("25.00") })
  end

  def post(amount, value_date, booking_day = value_date)
    @book.append(account: "ACC-T", amount: aed(amount), value_date:, booking_day:, kind: :credit, source: "T")
  end

  def fee_days = @book.where(kind: :fee).map(&:value_date)

  def test_one_fee_per_negative_day_never_twice
    post("-10.00", 1)
    @fees.run(@acc, @book, first_day: 1, day: 1)
    @fees.run(@acc, @book, first_day: 1, day: 2)
    assert_equal [1, 2], fee_days
    @fees.run(@acc, @book, first_day: 1, day: 2)
    assert_equal [1, 2], fee_days
  end

  def test_zero_is_not_negative
    post("0.01", 1)
    post("-0.01", 1)
    @fees.run(@acc, @book, first_day: 1, day: 1)
    assert_empty fee_days
  end

  def test_back_valued_debit_assesses_past_days_in_ascending_order
    post("30.00", 1)
    post("-40.00", 1, 3) # learned on day 3, counts from day 1
    post("20.00", 2, 2)
    @fees.run(@acc, @book, first_day: 1, day: 3)

    # Day 1: -10 -> fee -> -35. Day 2: -35 + 20 = -15 -> fee. Day 3: -40 -> fee.
    assert_equal [1, 2, 3], fee_days
    assert @book.where(kind: :fee).all? { _1.booking_day == 3 }
  end

  def test_fee_is_waived_not_deleted_when_its_trigger_goes_away
    post("-10.00", 1)
    @fees.run(@acc, @book, first_day: 1, day: 1)
    post("10.00", 1, 2) # e.g. a reversal learned on day 2
    @fees.run(@acc, @book, first_day: 1, day: 2)
    @fees.run(@acc, @book, first_day: 1, day: 2)

    assert_equal 1, @book.where(kind: :fee).size
    waivers = @book.where(kind: :fee_waiver)
    assert_equal 1, waivers.size
    assert_equal @book.where(kind: :fee).first.id, waivers.first.reverses
    assert_equal aed("0.00"), @book.balance(@acc, as_of: 2, known_by: 2)
  end

  def test_missing_fee_for_a_currency_is_reported_once_not_invented
    bhd_acc = Ledger::Account.new(id: "ACC-B", currency: "BHD")
    @book.append(account: "ACC-B", amount: bhd("-1.000"), value_date: 1, booking_day: 1, kind: :debit, source: "T")
    first = @fees.run(bhd_acc, @book, first_day: 1, day: 1)
    again = @fees.run(bhd_acc, @book, first_day: 1, day: 1)

    assert_equal [:NO_FEE_CONFIGURED], first.map(&:code)
    assert_empty again
    assert_empty @book.where(kind: :fee)
  end
end
