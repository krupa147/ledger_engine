# frozen_string_literal: true

require_relative "../test_helper"

class BookTest < Minitest::Test
  include TestHelpers

  def setup
    @book = Ledger::Book.new
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
  end

  def post(amount, value_date:, booking_day:, kind: :credit)
    @book.append(account: "ACC-T", amount: aed(amount), value_date:, booking_day:, kind:, source: "T")
  end

  def test_balance_filters_on_value_date_and_booking_day
    post("100.00", value_date: 1, booking_day: 1)
    post("-30.00", value_date: 1, booking_day: 3) # back-valued, learned on day 3

    assert_equal aed("100.00"), @book.balance(@acc, as_of: 1, known_by: 2)
    assert_equal aed("70.00"), @book.balance(@acc, as_of: 1, known_by: 3)
  end

  def test_balance_can_exclude_kinds
    post("100.00", value_date: 1, booking_day: 1)
    post("-25.00", value_date: 1, booking_day: 1, kind: :fee)
    assert_equal aed("100.00"), @book.balance(@acc, as_of: 1, known_by: 1, except_kinds: [:fee])
  end

  def test_entries_are_frozen_and_the_list_cannot_be_reached
    post("1.00", value_date: 1, booking_day: 1)
    list = @book.entries
    assert list.frozen?
    assert list.first.frozen?
    assert_raises(FrozenError) { list << :anything }
    assert_raises(FrozenError) { list.first.instance_variable_set(:@amount, aed("9.00")) }
    refute_respond_to list.first, :amount=
    refute_respond_to @book, :delete
    refute_respond_to @book, :update
    assert_equal 1, @book.size
  end
end
