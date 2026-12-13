# NUMBERS

Every constant in the code, where it lives, and why that value and not half
of it. All live in `lib/ledger/config.rb` or `lib/ledger/currency.rb` unless
noted.

| Constant | Value | Why this value, not half of it |
| --- | --- | --- |
| Overdraft fee, AED | `Money.new(2_500, "AED")` = 25.00 | Given by the brief. Half (12.50) would be a pricing decision, not a design one. Stored as 2,500 minor units so it can never pick up a float error. |
| Overdraft fee, BHD | absent | The brief prices the fee only in AED and gives no exchange rate. Halving or converting would invent a number; the engine reports `NO_FEE_CONFIGURED` instead. |
| Fees per account per day | 1 | Given. Enforced by checking for an existing FEE at that value date, not by a counter, so re-running a close cannot double it. |
| Daily interest rate | `Rational(4, 10_000)` = 0.04% | Given. A Rational keeps 465.00 x rate = 18.6 minor units exact until the one rounding step. Half the rate would halve every accrual. A float 0.0004 is not exactly representable. |
| AED exponent | 2 | ISO 4217 minor unit for the UAE dirham (fils = 1/100). |
| BHD exponent | 3 | ISO 4217 minor unit for the Bahraini dinar (fils = 1/1000). At 2 dp, 10.000 / 3 would lose 0.003 instead of placing 0.001. |
| Window | days 1..6 | Given. Interest capitalizes on Day 6 itself (not "after"), so the Day 6 report shows it. |
| Fee threshold | balance < 0 | "Negative" excludes zero. |
| Interest threshold | balance > 0 | "Positive balances only" excludes zero. |
| Authorization floor | available after hold >= 0 | "At or above zero" includes zero. |
| Rounding tie rule | half-even | Unbiased over many accruals. Half-up would also give identical output here: no value in this stream is a tie. |
| Instalment remainder position | last part(s) | Any position sums correctly. The last keeps the first n-1 equal. |
| Opening entry value date | window start - 1 (day 0) | So an opening balance counts for Day 1. Not used: both openings are zero. |
| Entry IDs | `L001`... | Sequence in append order; three digits is plenty for an in-memory replay and keeps output aligned. |

## Derived numbers worth checking by hand

| Number | Working |
| --- | --- |
| Day 2 close at end of Day 5, before fees | 1,200.00 - 950.00 - 620.00 = **-370.00** |
| Auth-B available at decision | 1,200 - 950 - 620 + 400 - 185 = **-155.00**, so 90.00 is declined |
| ACC-001 Day 5 close as known Day 5 | -155.00 - 3 x 25.00 = **-230.00** |
| ACC-001 Day 6 | -230.00 + 620.00 (E9) + 75.00 (waivers) + 1.02 = **466.02** |
| ACC-001 interest | exact 0.10 + 0.10 + 0.26 + 3 x 0.186 = 1.018, rounds to **1.02** |
| ACC-002 | 3.333 + 3.333 + 3.334 = 10.000; interest 2 x 0.004 = 0.008; **10.008** |
