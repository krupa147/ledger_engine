# frozen_string_literal: true

require_relative "../test_helper"

class SettlementTest < Minitest::Test
  include TestHelpers

  def setup
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
    @book = Ledger::Book.new
    @auths = Ledger::AuthorizationBook.new
    @proc = Ledger::Processor.new(accounts: { "ACC-T" => @acc }, book: @book, auths: @auths)
    run_event(ev("C", :credit, amount: aed("100.00"), value_date: 1))
  end

  def ev(id, type, **attrs) = Ledger::Event.new(id:, day: 1, type:, account: "ACC-T", attrs:)
  def run_event(event) = @proc.process(event, 1)

  def test_partial_settlement_posts_the_settled_amount_and_releases_the_rest
    run_event(ev("A", :authorization, auth_id: "X", amount: aed("40.00"), value_date: 1))
    outcome = run_event(ev("S", :settlement, auth_id: "X", amount: aed("35.00"), value_date: 1))

    assert_equal :accepted, outcome.status
    assert_match(/released 5.00/, outcome.detail)
    assert_equal :settled, @auths.state("X")
    assert_equal aed("65.00"), @book.balance(@acc, as_of: 1, known_by: 1)
    assert_equal aed("0.00"), @auths.active_holds(@acc, known_by: 1)
  end

  def test_settlement_above_the_hold_is_rejected
    run_event(ev("A", :authorization, auth_id: "X", amount: aed("40.00"), value_date: 1))
    assert_equal :SETTLEMENT_EXCEEDS_HOLD, run_event(ev("S", :settlement, auth_id: "X", amount: aed("40.01"), value_date: 1)).reason
  end

  def test_settling_twice_or_settling_a_declined_auth_is_rejected
    run_event(ev("A", :authorization, auth_id: "X", amount: aed("40.00"), value_date: 1))
    run_event(ev("S1", :settlement, auth_id: "X", amount: aed("40.00"), value_date: 1))
    assert_equal :AUTHORIZATION_NOT_ACTIVE, run_event(ev("S2", :settlement, auth_id: "X", amount: aed("1.00"), value_date: 1)).reason

    run_event(ev("B", :authorization, auth_id: "Y", amount: aed("999.00"), value_date: 1))
    assert_equal :AUTHORIZATION_NOT_ACTIVE, run_event(ev("S3", :settlement, auth_id: "Y", amount: aed("1.00"), value_date: 1)).reason
  end

  def test_unknown_authorization_is_rejected_and_no_money_moves
    before = @book.size
    outcome = run_event(ev("S", :settlement, auth_id: "Auth-Z", amount: aed("10.00"), value_date: 1))
    assert_equal :UNKNOWN_AUTHORIZATION, outcome.reason
    assert_equal before, @book.size
  end
end
