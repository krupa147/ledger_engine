# frozen_string_literal: true

require_relative "../test_helper"

class EngineTest < Minitest::Test
  include TestHelpers

  def setup
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
  end

  def ev(id, day, type, **attrs) = Ledger::Event.new(id:, day:, type:, account: "ACC-T", attrs:)
  def run_events(events, window: 1..3) = Ledger::Engine.new(accounts: [@acc], window:, fee_schedule: Ledger::Config::FEE_SCHEDULE, daily_rate: 0).run(events)

  def test_closes_every_day_once_in_order_even_without_events
    report = run_events([ev("C", 1, :credit, amount: aed("10.00"), value_date: 1)])
    assert_equal [1, 2, 3], report.snapshots.map(&:day)
  end

  def test_snapshot_is_what_was_known_that_evening
    report = run_events([
      ev("C", 1, :credit, amount: aed("10.00"), value_date: 1),
      ev("D", 3, :debit, amount: aed("4.00"), value_date: 1) # back-dated, learned on day 3
    ])
    assert_equal aed("10.00"), report.snapshot(2).balances["ACC-T"][:ledger]
    assert_equal aed("6.00"), report.snapshot(3).balances["ACC-T"][:ledger]
  end

  def test_late_event_is_booked_on_the_current_day_with_a_warning
    report = run_events([
      ev("A", 2, :credit, amount: aed("1.00"), value_date: 2),
      ev("LATE", 1, :credit, amount: aed("5.00"), value_date: 1)
    ])
    entry = report.book.where(source: "LATE").first
    assert_equal 2, entry.booking_day
    assert_equal 1, entry.value_date
    assert_match(/LATE_EVENT LATE/, report.snapshot(2).warnings.first)
    assert_equal aed("0.00"), report.snapshot(1).balances["ACC-T"][:ledger]
  end

  def test_event_after_the_window_is_rejected
    report = run_events([ev("X", 4, :credit, amount: aed("1.00"), value_date: 4)])
    assert_equal :OUTSIDE_WINDOW, report.outcome("X").reason
    assert_empty report.book.entries
  end

  def test_fee_pass_runs_at_each_close
    report = run_events([ev("D", 1, :debit, amount: aed("1.00"), value_date: 1)])
    assert_equal [1, 2, 3], report.book.where(kind: :fee).map(&:value_date)
  end
end
