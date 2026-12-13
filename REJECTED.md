# REJECTED

## Acceptance criteria

Four of the eight criteria are wrong and are refused: **2, 6, 7, 8**.
Criterion 4 is accepted with a rewording. Every criterion has a test in
`test/criteria/acceptance_criteria_test.rb`; tests for refused criteria assert
the correct behaviour and carry `rejected` in their names.

| # | Criterion | Verdict |
| --- | --- | --- |
| 1 | Day 2 close at end of Day 5, before fees, is AED -370.00 | Accepted |
| 2 | E7 causes exactly one overdraft fee, on Day 2 | **Rejected** |
| 3 | Day 4 settlement of Auth-A must be accepted | Accepted |
| 4 | Settlement with an unknown authorization ID is rejected; funds stay | Accepted, reworded |
| 5 | If Auth-B is approved, its hold reduces available, not ledger | Accepted |
| 6 | After E9, all balances and fees return to pre-E7 values | **Rejected** |
| 7 | The three BHD instalments must each be BHD 3.334 | **Rejected** |
| 8 | If rounded accruals miss the total, the remainder is discarded | **Rejected** |

### 2. "E7 causes exactly one overdraft fee, on Day 2" - rejected

E7 is a debit of AED 620.00 with value date Day 2, booked on Day 5. At the end
of Day 5 the closing balances by value date are:

| Day | Before fee | Fee? | After fee |
| --- | --- | --- | --- |
| 2 | 1,200.00 - 950.00 - 620.00 = -370.00 | yes | -395.00 |
| 3 | -395.00 + 400.00 = 5.00 | no | 5.00 |
| 4 | 5.00 - 185.00 (Auth-A) = -180.00 | yes | -205.00 |
| 5 | -205.00 | yes | -230.00 |

E7 causes **three** fees. Note that the Day 2 fee itself is what keeps Day 3
from being +30.00 and makes Day 4 negative; any design that assesses Day 2
only has ignored its own fee.

### 4. Unknown authorization - accepted with a rewording

Read literally ("an authorization ID not present in the ledger"), this
rejects every settlement, Auth-A included, because authorizations are holds
and never ledger entries. I implement the intent: a settlement is rejected
unless the authorization book holds an **ACTIVE** authorization with that ID.
This also rejects settling a DECLINED or already SETTLED authorization. E6
(Auth-Z) is rejected with `UNKNOWN_AUTHORIZATION` and books nothing.

### 5. Auth-B hold - accepted

The statement is a correct invariant. In the actual stream Auth-B is declined
(available -155.00 when E8 arrives, because E7 was booked just before), so the
test proves the rule on a synthetic account.

### 6. "After E9, all balances and fees return to their pre-E7 values" - rejected

Two independent reasons:

1. **Append-only.** The three FEE entries are never removed. E9 makes the
   fees unjustified, so three FEE_WAIVER entries offset them. Net fees return
   to zero, but fee *assessments* do not: six records exist that did not exist
   before E7.
2. **Authorization decisions are point-in-time.** Auth-B was evaluated on Day 5
   with E7 on the books and declined. Without E7 it would have been approved
   (465.00 - 90.00 >= 0) and would still be holding 90.00 on Day 6. The test
   replays the stream without E7/E9: ledger matches (466.02), available does
   not (376.02 there vs 466.02 here). That difference cannot be restored by
   any entry, because re-deciding a past authorization would mean the system
   told the merchant something different from what it now claims.

### 7. "Each instalment must be BHD 3.334" - rejected

3 x 3.334 = 10.002. That credits BHD 0.002 that nobody paid. BHD has 3 decimal
places, so 10.000 / 3 cannot be split into equal parts. The largest-remainder
split is 3.333 + 3.333 + 3.334 = 10.000 exactly.

### 8. "The remainder is discarded" - rejected

It contradicts a non-negotiable rule: the rounded daily accruals must sum
exactly to the capitalized total. With cumulative rounding there is never a
remainder. ACC-001: exact total 1.018, capitalized 1.02, dailies
0.10 + 0.10 + 0.26 + 0.19 + 0.18 + 0.19 = 1.02.

## Approaches abandoned mid-build

| Approach | Why it was dropped |
| --- | --- |
| A mutable `balance` field on each account | E7 and E9 are back-valued. A running balance cannot answer "what was Day 2's close as known on Day 5" without replaying anyway. Balances became a query. |
| Authorizations as ledger entries with an `is_hold` flag | Every balance query would need to remember to filter them out, and "ledger balance excludes holds" would be a convention, not a structure. Moved to a separate AuthorizationBook. |
| Assessing a fee the moment a back-valued debit is booked | Two back-valued events on one day would assess, then need un-assessing within the same day. An end-of-day pass sees the day's full picture once. |
| Deleting fees when their trigger is reversed | Violates append-only. Replaced by FEE_WAIVER entries that point at the fee they offset. |
| Rounding each day's interest on its own | Gives 1.03 against an exact 1.018 (1.02), breaking the sum rule. Replaced by cumulative rounding. |
| Spreading the instalment remainder to the first part | Valid, but putting it on the last part keeps the first n-1 identical and is easier to explain on a statement. |
| Calling the split/rounding module `Allocator` | Renamed `Splitter`: the name says what it does. |
| Holds that expire, settlement tolerance, merchant data | Not built: the brief gives no expiry period, tolerance or merchant fields. Recorded as open questions Q1-Q3 in AMBIGUITIES.md instead of inventing values. |
| `Float` amounts, then `BigDecimal` | Float cannot represent 0.10 exactly. BigDecimal works but lets precision drift per call site. Integer minor units make precision a property of the currency. |
| Processing events sorted by booking day | Would silently "fix" E10's order. The spec says replay in the given order, so E10 is processed last and flagged LATE_EVENT instead. |
