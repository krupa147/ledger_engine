# frozen_string_literal: true

require_relative "../test_helper"

class AuthorizationBookTest < Minitest::Test
  include TestHelpers

  def setup
    @auths = Ledger::AuthorizationBook.new
    @acc = Ledger::Account.new(id: "ACC-T", currency: "AED")
  end

  def test_state_is_the_latest_transition_known_by_a_day
    @auths.record(auth_id: "A", account: "ACC-T", state: :active, amount: aed("200.00"), booking_day: 2, source: "E", detail: nil)
    @auths.record(auth_id: "A", account: "ACC-T", state: :settled, amount: aed("185.00"), booking_day: 4, source: "E", detail: nil)

    assert_equal :active, @auths.state("A", known_by: 3)
    assert_equal :settled, @auths.state("A", known_by: 4)
    assert_equal 2, @auths.transitions.size # history kept, nothing overwritten
  end

  def test_only_active_auths_count_as_holds
    @auths.record(auth_id: "A", account: "ACC-T", state: :active, amount: aed("200.00"), booking_day: 2, source: "E", detail: nil)
    @auths.record(auth_id: "B", account: "ACC-T", state: :declined, amount: aed("90.00"), booking_day: 2, source: "E", detail: nil)

    assert_equal aed("200.00"), @auths.active_holds(@acc, known_by: 2)
    assert_equal aed("0.00"), @auths.active_holds(@acc, known_by: 1)
  end
end
