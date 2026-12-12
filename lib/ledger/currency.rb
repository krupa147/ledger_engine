# frozen_string_literal: true

module Ledger
  class UnknownCurrency < StandardError; end

  # An ISO 4217 code and its minor-unit exponent. Immutable.
  class Currency
    attr_reader :code, :exponent

    def initialize(code, exponent)
      @code = code.to_s.dup.freeze
      @exponent = Integer(exponent)
      freeze
    end

    # Number of minor units in one major unit: 100 for AED, 1000 for BHD.
    def scale = 10**exponent

    def ==(other) = other.is_a?(Currency) && other.code == code
    alias eql? ==
    def hash = code.hash
    def to_s = code
    def inspect = "#<Currency #{code}/#{exponent}>"

    REGISTRY = {
      "AED" => new("AED", 2),
      "BHD" => new("BHD", 3)
    }.freeze

    def self.fetch(code)
      return code if code.is_a?(Currency)

      REGISTRY.fetch(code.to_s) { raise UnknownCurrency, "unknown currency #{code}" }
    end
  end
end
