# frozen_string_literal: true

require_relative "test_helper"
require "data/event_stream"

# Pins every number of the per-day output for E1..E10.
class ReplayTest < Minitest::Test
  include TestHelpers

  EXPECTED = {
    #   ACC-001 ledger, holds, available,  ACC-002 ledger
    1 => ["250.00", "0.00", "250.00", "0.000"],
    2 => ["250.00", "200.00", "50.00", "0.000"],
    3 => ["650.00", "200.00", "450.00", "0.000"],
    4 => ["465.00", "0.00", "465.00", "0.000"],
    5 => ["-230.00", "0.00", "-230.00", "0.000"],
    6 => ["466.02", "0.00", "466.02", "10.008"]
  }.freeze

  def setup
    @report = EventStream.replay
  end

  def test_daily_balances
    EXPECTED.each do |day, (ledger, holds, available, bhd_ledger)|
      b = @report.snapshot(day).balances
      assert_equal [ledger, holds, available], b["ACC-001"].values_at(:ledger, :holds, :available).map(&:to_s), "day #{day}"
      assert_equal bhd_ledger, b["ACC-002"][:ledger].to_s, "day #{day}"
    end
  end

  def test_postings_per_day
    summary = ->(day) { @report.snapshot(day).postings.map { "#{_1.account} #{_1.kind} #{_1.amount} vd#{_1.value_date}" } }
    (1..4).each { assert_empty summary.(_1), "day #{_1}" }
    assert_equal ["ACC-001 fee -25.00 vd2", "ACC-001 fee -25.00 vd4", "ACC-001 fee -25.00 vd5"], summary.(5)
    assert_equal ["ACC-001 fee_waiver 25.00 vd2", "ACC-001 fee_waiver 25.00 vd4", "ACC-001 fee_waiver 25.00 vd5",
                  "ACC-001 interest 1.02 vd6", "ACC-002 interest 0.008 vd6"], summary.(6)
  end

  def test_authorization_states_per_day
    states = ->(day) { @report.snapshot(day).auths.transform_values(&:state) }
    assert_equal({}, states.(1))
    assert_equal({ "Auth-A" => :active }, states.(2))
    assert_equal({ "Auth-A" => :settled }, states.(4))
    assert_equal({ "Auth-A" => :settled, "Auth-B" => :declined }, states.(5))
    assert_equal({ "Auth-A" => :settled, "Auth-B" => :declined }, states.(6))
  end

  def test_errors_and_warnings
    assert_equal ["E6 rejected: UNKNOWN_AUTHORIZATION (Auth-Z)"], @report.snapshot(4).errors
    [1, 2, 3, 5, 6].each { assert_empty @report.snapshot(_1).errors, "day #{_1}" }
    assert_equal 1, @report.snapshot(6).warnings.size
    assert_match(/LATE_EVENT E10/, @report.snapshot(6).warnings.first)
  end

  def test_interest_accruals
    assert_equal %w[0.10 0.10 0.26 0.19 0.18 0.19], @report.interest_accruals("ACC-001").values.map(&:to_s)
    assert_equal %w[0.000 0.000 0.000 0.000 0.004 0.004], @report.interest_accruals("ACC-002").values.map(&:to_s)
  end

  def test_replay_is_deterministic
    again = EventStream.replay
    assert_equal @report.book.entries.map(&:to_h), again.book.entries.map(&:to_h)
  end
end
