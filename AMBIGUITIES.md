# AMBIGUITIES

Every place the brief could reasonably be read two ways, the reading chosen,
and the questions still open.

## Resolved

Each resolution is covered by a test.

| # | Ambiguity | Resolution | Why |
| --- | --- | --- | --- |
| A1 | "Closing ledger balance of day d": as known when? | Two axes. Value date <= d, and booking day <= the day being reported. Daily output is a snapshot of what was known that evening. | Without the second axis, a Day 2 report printed on Day 2 would change after E7 arrives on Day 5. |
| A2 | E10 is dated Day 5 but listed after E9 (Day 6) | Replay in the given order. E10 is booked on Day 6 with value date 5 and flagged `LATE_EVENT`. The Day 5 report shows ACC-002 at 0.000. | The brief says "replayed in this order". A business day that has closed does not reopen. |
| A3 | When is a fee for a back-valued negative day assessed? | In the end-of-day pass of the day the debit is learned (Day 5), with value date = the negative day. | The brief says the fee is booked with value date equal to the day assessed. |
| A4 | Do fees caused by E7 survive E9? | No. Each fee whose day is no longer negative (excluding the fee itself) is offset by a FEE_WAIVER. The FEE entry stays. | Charging a customer for a debit that was reversed as an error is wrong; deleting the fee breaks append-only. |
| A5 | Does a fee count toward later days' balances? | Yes; it is an ordinary entry. Days are evaluated in ascending order. | Day 3 is therefore +5.00 (not +30.00) and Day 4 goes negative. |
| A6 | The fee is AED 25.00, but ACC-002 is in BHD | No exchange rate is given, so none is invented. The fee schedule is keyed by currency; BHD has no entry; a negative BHD account reports `NO_FEE_CONFIGURED` once per day. | ACC-002 never goes negative, so this only appears in a unit test. |
| A7 | Is exactly 0.00 overdrawn? Does it earn interest? | Neither. Fee needs < 0, interest needs > 0. | "Negative" and "positive" both exclude zero. |
| A8 | "At or above zero" for authorizations | Exactly zero available after the hold approves. | Literal reading. |
| A9 | Available balance at authorization: which holds? | Ledger as known now, minus all active holds on the account, minus the new hold. | "Active holds" is plural in the brief. |
| A10 | Interest basis: balance known that day, or final? | The final view at the end of Day 6. | Value dates exist so back-valued entries count. E7 and E9 net out; the fees and waivers net out. |
| A11 | Compounding | Simple. Accruals are added to the balance only at the single capitalization. | "Accruals capitalize as a single credit at end of Day 6." |
| A12 | Day 6 interest base | Day 6 close before the capitalization credit. Order on Day 6: fee pass, then interest. | Interest on its own credit would be compounding. |
| A13 | How to round so dailies sum to the total | Cumulative rounding (`Splitter.cumulative`): round the running exact total, book the difference. Total = round(exact total) = 1.02. | The alternative (total = sum of independently rounded days = 1.03) overpays 0.012 vs the stated rate. Trade-off documented in the failing test. |
| A14 | Rounding mode | Half-even. | Unbiased. No value in this stream is a tie, so it changes nothing printed. |
| A15 | "Three equal instalments" of BHD 10.000 | Impossible at 3 dp. 3.333, 3.333, 3.334. | Sum must be exact; see REJECTED.md #7. |
| A16 | Settlement for less than the hold (185 of 200) | Single capture. The settlement closes the authorization and releases 15.00. | The common card model; multi-capture would need an explicit "final" flag the stream does not carry. |
| A17 | Settlement for more than the hold | Rejected `SETTLEMENT_EXCEEDS_HOLD`; the authorization stays ACTIVE. | Not in the stream; the conservative choice. Tolerance is open question Q3. |
| A18 | Does a settlement need an available-balance check? | No. The funds were reserved at authorization. | Auth-A settles on Day 4 regardless of later events. |
| A19 | Auth-Z: reject, or force-post? | Rejected `UNKNOWN_AUTHORIZATION`; no money moves. | Card schemes do allow force-posted clearings, but there is no scheme in scope and the criteria ask for rejection. An exception queue would be the extension point. |
| A20 | Should later events re-decide earlier authorizations? | No. Auth-A stays approved after E7 makes Day 2 negative; Auth-B stays declined after E9. | An authorization is an answer already given to a merchant. |
| A21 | Reversal: what if its value date differs from the original? | Rejected `VALUE_DATE_MISMATCH`. E9 says Day 2, matching E7. | A reversal must cancel exactly what it reverses. |
| A22 | Reversal of a reversal, or reversing twice | Both rejected. | Prevents an entry flapping on and off. |
| A23 | Opening balances of 0.00 / 0.000 | Not booked. A non-zero opening balance would be an OPENING entry dated the day before the window. | Zero entries add noise to every listing. |
| A24 | Auth-B is never settled: does the hold expire? | No expiry inside the window. | Moot here (declined), but an approved hold would still count on Day 6. The expiry period is open question Q1. |
| A25 | Events dated after the window | Rejected `OUTSIDE_WINDOW`. | None in the stream. |
| A26 | Where does a "fee assessment" appear in output? | The day it is booked (Day 5), listing the value date it counts for. | That is when the bank would tell the customer. |

## Open questions

Questions the brief does not answer and the implementation deliberately leaves
unresolved. Each states what the code does today.

### Q1. How long does a hold need to stay active before it is released?

- **The gap:** an authorization that is approved but never settled stays
  ACTIVE indefinitely and keeps reducing available balance. There is no
  expiry, no merchant void and no bank-side cancellation.
- **What the code does today:** nothing releases it. Inside this event stream
  it has no effect, because the only unsettled authorization (Auth-B) is
  declined, so no hold is left over.
- **What needs deciding:**
  - the expiry period, and whether it varies by merchant type (hotels and car
    rental usually hold longer than retail)
  - whether expiry runs at end of day or at the exact time
  - what happens to a settlement that arrives after its hold has expired
    (post it as a force-post, reject it, or send it to review)
- **How it would be built:** a new EXPIRED state appended as an
  AuthTransition by the end-of-day close, with no ledger entry, since the hold
  was never in the ledger.

### Q2. Which merchant is behind an authorization?

- **The gap:** authorizations carry an auth ID, account and amount only. There
  is no merchant ID and no merchant category code.
- **What the code does today:** treats every authorization the same way.
- **Why it matters:** expiry periods (Q1) and over-hold tolerance (Q3) usually
  depend on the merchant type, and disputes (Q4) need to know who the merchant
  was.

### Q3. How far above the hold may a settlement go?

- **The gap:** restaurants (tips) and fuel stations routinely settle for more
  than they authorized.
- **What the code does today:** rejects any settlement above the hold with
  SETTLEMENT_EXCEEDS_HOLD and leaves the authorization ACTIVE.
- **What needs deciding:** a tolerance (percentage or fixed amount, possibly
  per merchant type), and what happens above it: post and flag for dispute,
  or reject.

### Q4. How are disputes and chargebacks handled?

- **The gap:** there is no way for a customer to dispute a settled amount, and
  no chargeback flow.
- **What the code does today:** nothing. A reversal can refund a settlement,
  but it is not linked to a dispute and the authorization stays SETTLED.
- **What needs deciding:** the dispute states, who can open one, and whether
  provisional credit is booked while it is investigated.

### Q5. Should the AuthorizationBook itself block invalid state changes?

- **The gap:** AuthorizationBook#record accepts any transition, for example
  ACTIVE after SETTLED.
- **What the code does today:** only the Processor enforces the allowed
  changes (new -> ACTIVE or DECLINED, ACTIVE -> SETTLED). A bug in another
  caller could revive a settled hold.
- **What needs deciding:** whether to move the allowed-transition table into
  the AuthorizationBook so any invalid step raises, regardless of caller.
