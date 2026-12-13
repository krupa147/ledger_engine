# frozen_string_literal: true

require_relative "../test_helper"
require "data/event_stream"

# One test per acceptance criterion. Rejected criteria (see REJECTED.md) are
# tested for the CORRECT behaviour, and the test name says it was rejected.
class AcceptanceCriteriaTest < Minitest::Test
  include TestHelpers

  def setup
    @report = EventStream.replay
    @acc1 = @report.account("ACC-001")
    @book = @report.book
  end

  def entries(**conditions) = @book.where(**conditions)

  # 1. ACCEPTED
  def test_criterion_1_day2_close_seen_end_of_day5_before_fees_is_minus_370
    bal = @book.balance(@acc1, as_of: 2, known_by: 5, except_kinds: %i[fee fee_waiver])
    assert_equal aed("-370.00"), bal
  end

  # 2. REJECTED: E7 causes three fees, not one.
  def test_criterion_2_rejected_e7_causes_three_fees_days_2_4_5
    fees = entries(account: "ACC-001", kind: :fee)
    assert_equal [2, 4, 5], fees.map(&:value_date)
    assert(fees.all? { _1.booking_day == 5 })
    # Day 3 survives only because the Day 2 fee leaves it at +5.00.
    assert_equal aed("5.00"), @book.balance(@acc1, as_of: 3, known_by: 5)
  end

  # 3. ACCEPTED
  def test_criterion_3_auth_a_settlement_is_accepted
    assert_equal :accepted, @report.outcome("E5").status
    assert_equal [aed("-185.00")], entries(source: "E5").map(&:amount)
  end

  # 4. ACCEPTED, reworded: "no ACTIVE authorization in the authorization book".
  def test_criterion_4_settlement_without_an_active_authorization_is_rejected_and_no_money_moves
    assert_equal :UNKNOWN_AUTHORIZATION, @report.outcome("E6").reason
    assert_empty entries(source: "E6")
  end

  # 5. ACCEPTED. Auth-B is in fact declined, so the rule is proven on a
  # synthetic account where the authorization is approved.
  def test_criterion_5_an_approved_hold_reduces_available_but_not_ledger
    assert_equal :declined, @report.auths.state("Auth-B")

    acc = Ledger::Account.new(id: "ACC-S", currency: "AED")
    events = [
      Ledger::Event.new(id: "S1", day: 1, type: :credit, account: "ACC-S", attrs: { amount: aed("100.00"), value_date: 1 }),
      Ledger::Event.new(id: "S2", day: 1, type: :authorization, account: "ACC-S", attrs: { auth_id: "H", amount: aed("90.00"), value_date: 1 })
    ]
    b = Ledger::Config.engine([acc]).run(events).snapshot(1).balances["ACC-S"]
    assert_equal aed("100.00"), b[:ledger]
    assert_equal aed("10.00"), b[:available]
  end

  # 6. REJECTED: fee records persist, and the Auth-B decision cannot be undone.
  def test_criterion_6_rejected_after_e9_fees_and_available_do_not_return_to_pre_e7
    assert_equal 3, entries(kind: :fee).size
    assert_equal 3, entries(kind: :fee_waiver).size

    without_e7 = EventStream.replay(EventStream::EVENTS.reject { %w[E7 E9].include?(_1.id) })
    assert_equal :active, without_e7.auths.state("Auth-B")

    actual = @report.snapshot(6).balances["ACC-001"]
    counterfactual = without_e7.snapshot(6).balances["ACC-001"]
    assert_equal counterfactual[:ledger], actual[:ledger] # ledger does come back...
    refute_equal counterfactual[:available], actual[:available] # ...available does not
    assert_equal aed("90.00"), actual[:available] - counterfactual[:available]
  end

  # 7. REJECTED: 3 x 3.334 = 10.002 would create money.
  def test_criterion_7_rejected_instalments_are_3_333_3_333_3_334
    parts = entries(source: "E10").map(&:amount)
    assert_equal [bhd("3.333"), bhd("3.333"), bhd("3.334")], parts
    assert_equal bhd("10.000"), parts.reduce(:+)
  end

  # 8. REJECTED: there is never a remainder to discard.
  def test_criterion_8_rejected_rounded_accruals_sum_exactly_to_capitalized_total
    @report.interest.each_value do |res|
      assert_equal res.entry.amount, res.accruals.values.reduce(:+), res.account
    end
  end
end
