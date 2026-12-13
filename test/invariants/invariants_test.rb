# frozen_string_literal: true

require_relative "../test_helper"
require "data/event_stream"

class InvariantsTest < Minitest::Test
  include TestHelpers

  def setup
    @report = EventStream.replay
    @entries = @report.book.entries
  end

  # Append-only: replaying a prefix of the stream gives a prefix of the entries.
  # If anything had been changed or removed later, the prefix would differ.
  def test_ledger_is_append_only_across_the_replay
    EventStream::EVENTS.size.times do |n|
      partial = Ledger::Config.engine(EventStream::ACCOUNTS).run(EventStream::EVENTS.first(n)).book.entries
      shared = partial.take_while { |e| e.booking_day < EventStream::EVENTS[n].day }
      assert_equal shared.map(&:to_h), @entries.first(shared.size).map(&:to_h), "after #{n} events"
    end
  end

  def test_records_are_frozen_and_have_no_writers
    assert @entries.frozen?
    assert(@entries.all?(&:frozen?))
    assert(@report.auths.transitions.all?(&:frozen?))
    assert(@report.outcomes.all?(&:frozen?))
    assert(EventStream::EVENTS.all? { _1.frozen? && _1.attrs.frozen? })
    %i[delete remove update clear].each { refute_respond_to @report.book, _1 }
  end

  def test_holds_never_appear_in_the_ledger
    refute(@entries.any? { _1.kind == :authorization || _1.source == "E3" || _1.source == "E8" })
  end

  def test_at_most_one_fee_per_account_per_value_date
    fees = @entries.select { _1.kind == :fee }.map { [_1.account, _1.value_date] }
    assert_equal fees.uniq, fees
  end

  def test_every_waiver_points_at_a_fee_and_no_fee_is_waived_twice
    waivers = @entries.select { _1.kind == :fee_waiver }
    assert(waivers.all? { @report.book.find(_1.reverses)&.kind == :fee })
    assert_equal waivers.map(&:reverses).uniq, waivers.map(&:reverses)
  end

  def test_every_amount_has_exactly_its_currency_precision
    @entries.each do |e|
      assert_equal @report.account(e.account).currency, e.amount.currency
      assert_kind_of Integer, e.amount.minor
    end
  end
end
