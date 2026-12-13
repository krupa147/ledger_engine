# ledger_engine

An in-memory, append-only account ledger core in plain Ruby. No web layer, no
persistence, no UI, no database, no gems.

## Requirements

Ruby 3.2 or newer (uses `Data.define`). Minitest ships with Ruby. Nothing to
install. If your Ruby reports `cannot load such file -- minitest`, run
`gem install minitest`.

## Run

```sh
ruby bin/replay                 # replays E1..E10 and prints each day
ruby test/run_all.rb            # full suite: expect 55 runs, exactly 1 failure
GREEN=1 ruby test/run_all.rb    # suite without the known failure: expect 54 runs, 0 failures
```

The one failure is deliberate. It lives in `test/known_failures/` and its
comments explain what it reveals about the design.

## Reading the replay output

Each `DAY n` block shows what was known at the end of business day n.

- **Closing ledger balance**: the sum of every entry with value date <= n that
  had been booked by day n. `holds` are active authorizations; `available` is
  ledger minus holds. Holds never enter the ledger.
- **Fee assessments and postings booked today**: FEE, FEE_WAIVER and INTEREST
  entries booked that day. `value date` is the day each one counts for, which
  can be earlier: Day 5 books fees for Days 2, 4 and 5. Ordinary credits and
  debits show only in the balance.
- **Authorization states**: the latest state of every authorization known that
  day, with the available balance at the moment it was decided.
- **Errors**: rejected events with a reason code. **Warnings**: events
  accepted but out of order (E10 arrives after Day 5 has closed).

The final block restates every value date as known at the end of Day 6. It is
the basis for interest and shows, per day, the closing balance, the exact
accrual, the booked (rounded) accrual, and the single capitalized credit.

Expected end state: ACC-001 **AED 466.02**, ACC-002 **BHD 10.008**.

## Design in one paragraph

Every entry carries a booking day (when the ledger learned it) and a value date
(when it counts). Balances are never stored; they are computed from entries on
both axes. Corrections are new entries: a REVERSAL for a reversed debit, a
FEE_WAIVER for each fee it caused. Authorizations live in a separate
AuthorizationBook of state transitions, so a hold can lower available balance
but never ledger balance. Money is an Integer count of minor units; rounding
happens only in `Rounding` and `Splitter`.

## Layout

```
lib/ledger/
  currency.rb, money.rb, rounding.rb   money as integer minor units
  splitter.rb                          exact splits and cumulative rounding
  records.rb                           frozen Data records
  book.rb                              append-only ledger, two-axis balance
  authorization_book.rb                holds as append-only transitions
  processor.rb                         applies one event, records an outcome
  fee_policy.rb                        overdraft fees and waivers
  interest_accrual.rb                  daily accrual, single capitalization
  business_clock.rb, engine.rb         replay order and end-of-day close
  config.rb                            every constant
  reporter.rb                          the printed report
data/event_stream.rb   accounts and E1..E10 exactly as given
bin/replay             the runnable replay
test/unit/             one file per component
test/invariants/       append-only, one fee per day, frozen records
test/criteria/         one test per acceptance criterion, accepted and rejected
test/replay_test.rb    every printed number pinned
test/known_failures/   the deliberately failing test
```

## Documents

- `AMBIGUITIES.md`: every ambiguity and how it was resolved, plus open questions
- `NUMBERS.md`: every constant and why that value
- `REJECTED.md`: refused acceptance criteria, and approaches abandoned mid-build
- `PRODUCTION_NOTES.md`: scale, value-dated entries, authorization lifecycle, what was cut
- `WORKLOG.md`: timestamped log of the work
