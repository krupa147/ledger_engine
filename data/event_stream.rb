# frozen_string_literal: true

require "ledger"

# The exercise's accounts and E1..E10, exactly as given and in the given order.
module EventStream
  include Ledger

  AED = ->(text) { Ledger::Money.parse(text, "AED") }
  BHD = ->(text) { Ledger::Money.parse(text, "BHD") }

  ACCOUNTS = [
    Ledger::Account.new(id: "ACC-001", currency: "AED", opening: AED["0.00"]),
    Ledger::Account.new(id: "ACC-002", currency: "BHD", opening: BHD["0.000"])
  ].freeze

  def self.event(id, day, type, account, **attrs) = Ledger::Event.new(id:, day:, type:, account:, attrs:)

  EVENTS = [
    event("E1",  1, :credit,        "ACC-001", amount: AED["1,200.00"], value_date: 1),
    event("E2",  1, :debit,         "ACC-001", amount: AED["950.00"], value_date: 1),
    event("E3",  2, :authorization, "ACC-001", auth_id: "Auth-A", amount: AED["200.00"], value_date: 2),
    event("E4",  3, :credit,        "ACC-001", amount: AED["400.00"], value_date: 3),
    event("E5",  4, :settlement,    "ACC-001", auth_id: "Auth-A", amount: AED["185.00"], value_date: 4),
    event("E6",  4, :settlement,    "ACC-001", auth_id: "Auth-Z", amount: AED["180.00"], value_date: 4),
    event("E7",  5, :debit,         "ACC-001", amount: AED["620.00"], value_date: 2),
    event("E8",  5, :authorization, "ACC-001", auth_id: "Auth-B", amount: AED["90.00"], value_date: 5),
    event("E9",  6, :reversal,      "ACC-001", reverses: "E7", value_date: 2),
    event("E10", 5, :credit,        "ACC-002", amount: BHD["10.000"], instalments: 3, value_date: 5)
  ].freeze

  def self.replay(events = EVENTS) = Ledger::Config.engine(ACCOUNTS).run(events)
end
