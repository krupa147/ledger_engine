# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
$LOAD_PATH.unshift File.expand_path("..", __dir__)
require "minitest/autorun"
require "ledger"

module TestHelpers
  def aed(text) = Ledger::Money.parse(text, "AED")
  def bhd(text) = Ledger::Money.parse(text, "BHD")
end
