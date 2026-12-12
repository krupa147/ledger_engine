# frozen_string_literal: true

require_relative "../test_helper"

class MoneyTest < Minitest::Test
  include TestHelpers

  def test_parses_to_integer_minor_units_at_currency_precision
    assert_equal 120_000, aed("1,200.00").minor
    assert_equal 10_000, bhd("10.000").minor
    assert_equal 1_000, bhd("1").minor
  end

  def test_refuses_more_decimals_than_the_currency_has
    assert_raises(Ledger::PrecisionError) { aed("1.005") }
    assert_raises(Ledger::PrecisionError) { bhd("3.3334") }
  end

  def test_refuses_mixing_currencies
    assert_raises(Ledger::CurrencyMismatch) { aed("1.00") + bhd("1.000") }
  end

  def test_refuses_floats_as_minor_units
    assert_raises(ArgumentError) { Ledger::Money.new(1.5, "AED") }
  end

  def test_formats_negative_values_and_own_precision
    assert_equal "-370.00", aed("-370.00").to_s
    assert_equal "0.000", bhd("0").to_s
    assert_equal "BHD 10.008", bhd("10.008").format
  end

  def test_is_frozen
    assert aed("1.00").frozen?
  end

  def test_half_even_rounding_of_exact_minor_units
    assert_equal 0, Ledger::Rounding.half_even(Rational(1, 2))
    assert_equal 2, Ledger::Rounding.half_even(Rational(3, 2))
    assert_equal 2, Ledger::Rounding.half_even(Rational(5, 2))
    assert_equal 19, Ledger::Rounding.half_even(Rational(186, 10))
    assert_equal(-19, Ledger::Rounding.half_even(Rational(-186, 10)))
  end
end
