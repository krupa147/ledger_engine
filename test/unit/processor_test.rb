# frozen_string_literal: true

require_relative "../test_helper"

class ProcessorTest < Minitest::Test
  include TestHelpers

  def setup
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
    @book = Ledger::Book.new
    @auths = Ledger::AuthorizationBook.new
    @proc = Ledger::Processor.new(accounts: { "ACC-T" => @acc }, book: @book, auths: @auths)
  end

  def ev(id, type, **attrs) = Ledger::Event.new(id:, day: 1, type:, account: "ACC-T", attrs:)
  def run_event(event) = @proc.process(event, 1)
  def balance = @book.balance(@acc, as_of: 9, known_by: 9)

  def test_credit_and_debit_post_signed_entries
    run_event(ev("C", :credit, amount: aed("100.00"), value_date: 1))
    run_event(ev("D", :debit, amount: aed("30.00"), value_date: 1))
    assert_equal aed("70.00"), balance
  end

  def test_instalments_sum_exactly
    run_event(ev("C", :credit, amount: aed("1.00"), value_date: 1, instalments: 3))
    assert_equal %w[0.33 0.33 0.34], @book.entries.map { _1.amount.to_s }
  end

  def test_rejects_wrong_currency_and_non_positive_amounts
    assert_equal :CURRENCY_MISMATCH, run_event(ev("X", :credit, amount: bhd("1.000"), value_date: 1)).reason
    assert_equal :INVALID_AMOUNT, run_event(ev("Y", :debit, amount: aed("0.00"), value_date: 1)).reason
    assert_equal 0, @book.size
  end

  def test_authorization_at_exactly_zero_available_is_approved
    run_event(ev("C", :credit, amount: aed("50.00"), value_date: 1))
    assert_equal :accepted, run_event(ev("A", :authorization, auth_id: "A1", amount: aed("50.00"), value_date: 1)).status
    assert_equal :declined, run_event(ev("B", :authorization, auth_id: "A2", amount: aed("0.01"), value_date: 1)).status
  end

  def test_reversal_once_only_and_never_of_a_reversal
    run_event(ev("D", :debit, amount: aed("10.00"), value_date: 1))
    assert_equal :accepted, run_event(ev("R1", :reversal, reverses: "D", value_date: 1)).status
    assert_equal :ALREADY_REVERSED, run_event(ev("R2", :reversal, reverses: "D", value_date: 1)).reason
    assert_equal :CANNOT_REVERSE_A_REVERSAL, run_event(ev("R3", :reversal, reverses: "R1", value_date: 1)).reason
    assert_equal :REVERSAL_TARGET_NOT_FOUND, run_event(ev("R4", :reversal, reverses: "NOPE", value_date: 1)).reason
    assert_equal aed("0.00"), balance
  end

  def test_reversal_with_a_different_value_date_is_rejected
    run_event(ev("D", :debit, amount: aed("10.00"), value_date: 2))
    assert_equal :VALUE_DATE_MISMATCH, run_event(ev("R", :reversal, reverses: "D", value_date: 3)).reason
  end
end
