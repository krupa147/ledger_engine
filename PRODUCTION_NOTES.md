# Production notes

Architectural decisions, trade-offs and production gaps that come directly
from this implementation. References are to classes in `lib/ledger/`; Q1-Q5
are the open questions in AMBIGUITIES.md.

## 1. Append-only at scale

**What breaks first at 100× volume: the authorization path, then day close.**

- `AuthorizationBook#active_holds` collects every auth ID, then calls
  `history` for each one, and each `history` call scans every transition
  again. The cost grows with the square of the number of transitions, and it
  sits on the one synchronous, latency-bound path (a merchant terminal is
  waiting). At 100× it is the first thing to miss a scheme timeout.
- `Book#balance` is a linear scan of all entries for every account.
  `FeePolicy#run` calls it once per past day, per account, per close, so a
  close costs roughly accounts × days elapsed × total entries. Growth in any
  of the three multiplies the others; the nightly batch breaks second.

**Where state grows without bound**

| State | Why it never shrinks |
| --- | --- |
| `Book @entries` | One global array, never partitioned or sealed. |
| Fee-pass lookback | `first_day..day` restarts at the window start every close, so every day ever booked is re-evaluated forever. |
| `AuthorizationBook @transitions` | Holds never expire, so ACTIVE auths accumulate and every scan includes them. |
| `Processor#outcomes`, `Engine @snapshots`, `FeePolicy @reported` | Append-only logs held in memory with no retention boundary. |

**Cheapest structural change that defers it: key by account, and put a
derived daily balance beside the log.**

Change `@entries` to a hash of account ID → entries, and maintain one more
derived map, `(account, value_date) → net amount`, updated inside `append`.
For the current-knowledge view, a balance becomes a prefix sum over days, not
a scan of every entry. Index transitions by account the same way and keep an
`active` set updated on each transition. The log stays the source of truth;
the indexes are caches that can be rebuilt from it, so append-only is not
weakened.

Pair it with a **back-valuation limit**: value dates older than a sealed
period are refused, and corrections land in the open period as adjustments.
That bounds the fee lookback to the open period instead of all history. The
two-axis `known_by` queries move to an offline reporting path over the log.

## 2. Value-dated entries in production (UAE-licensed bank)

A value date lets an entry change the past. Everything that was computed,
shown or reported for that past now has a second version.

**Operational surface**

- **Customer statements and notifications.** In this replay a later-booked
  debit created three fees for earlier days, assessed in one batch, and then
  waived them. A customer whose statement was issued between those moments
  received figures that were later changed. Statements need restatement or
  clear adjustment lines.
- **Interest and fee recomputation.** Every back-dated entry reopens interest
  for every day after its value date, and the fee pass for the same range.
  Cut-off times decide which day an entry is booked on, and they are not
  modelled here.
- **General ledger reconciliation.** The ledger works by value date, while the
  accounting system usually works by posting date. Without a daily
  reconciliation between the two, back-dated entries surface as unexplained
  breaks.
- **Period close.** A value date inside an accounting period that has already
  closed changes reported financials. It must be booked in the open period
  with the original value date kept for interest only.
- **Fraud surface.** Back-valuation is a known way to manipulate interest,
  hide overdrafts or move balances across a reporting date. It needs the same
  scrutiny as a manual journal entry.

**Regulatory surface**

- **Consumer protection.** The CBUAE Consumer Protection Regulation (Circular
  No. 8/2020) and its Standards require fees to be disclosed before the
  customer commits. They also cap certain fees through a maximum-fees annexure.
  A fee assessed retrospectively still has to respect the disclosure rules and
  any applicable cap, and the customer has to be told when and why it was
  charged. The Standards also restrict applying account fees that push a
  blocked account into overdraft.
- **Record keeping.** UAE AML/CFT rules require transaction records to be
  kept for at least five years. Both the original entry and every correction
  must be reproducible. The append-only design helps; deleting or rewriting
  an entry would make it non-compliant.
- **Regulatory returns.** Returns already submitted for a past date may be
  wrong once a back-dated entry lands. A policy is needed for when a
  restatement is filed and when an adjustment is reported in the current
  period.

**Control to add before go-live: a back-valuation tolerance with maker-checker.**
Entries dated up to one business day back post automatically. Anything older
needs a reason code and approval by a second person, recorded with both user
IDs on the entry. Entries dated into a closed accounting or statement period
are refused and must be rebooked in the open period. Today `Processor` accepts
a debit dated several days back with no check at all.

## 3. Authorization lifecycle

My model has three states: ACTIVE, DECLINED, SETTLED. Apart from a settlement
that matches the hold exactly, an authorization can end only in the ways
below.

| How it ends in my model | Real-world scenario | Behaviour I would mandate |
| --- | --- | --- |
| **DECLINED when requested** (available below zero after the hold) | Insufficient funds at the terminal. | Return the decline code; create no hold; never approve it later. A new attempt must be a new request with a new decision. Already implemented. |
| **SETTLED for less than the hold** (remainder released) | Fuel or hotel pre-authorization finalized at the real amount, or a smaller final basket. | Release the remainder in the same step (implemented). For merchant categories that clear in several parts (split shipments), allow multiple partial clearings against one hold and release only on the final one. |
| **Never ends: stays ACTIVE indefinitely** | Abandoned purchase, merchant never clears, or a lost clearing file. | Add EXPIRED (open question Q1). Release the hold after a configurable period per merchant category (longer for hotels and car rental). A clearing that arrives after expiry posts as a force-post and goes to review. This is the most serious gap: today a stale hold blocks the customer's money forever. |
| **A second request with the same ID is rejected** (`DUPLICATE_AUTHORIZATION`) | Network retry after a timeout. | Make it idempotent: return the original decision and change nothing. Rejecting a retry can make the merchant treat an approved payment as failed. |

Settlement attempts that fail do **not** end the authorization. It stays as it
was, and production needs a rule for each case:

| Failed settlement | Real-world scenario | Mandated behaviour |
| --- | --- | --- |
| Amount above the hold | Restaurant tip, fuel over-clearing. | Accept within a tolerance per merchant category (open question Q3) and release the hold. Above the tolerance, post the clearing and flag it for a dispute; never leave both the hold and the clearing unresolved. |
| Second settlement on a SETTLED auth | Duplicate presentment, or a legitimate multi-clearing. | Tell them apart using the scheme's clearing sequence numbers. Reject duplicates; accept legitimate partial clearings. |
| Account mismatch | Misrouted clearing record. | Exception queue for operations; no money moves. |

Two further gaps sit underneath all of this. Authorizations carry no merchant
ID or merchant category (open question Q2), so none of the per-merchant rules
above can be applied yet. And AuthorizationBook#record accepts any transition;
only the Processor enforces the allowed ones (open question Q5).

Terminal states the model lacks entirely: **VOIDED** (the merchant cancels
before clearing), **REVERSED** (the network reverses an approval it could not
deliver), **CANCELLED** (the bank blocks the card for fraud and releases the
holds), and **INCREMENTED** (a hotel raises the hold). Each needs its own event
type and its own transition.

## 4. What I cut and why

| Simplification | Production risk it defers |
| --- | --- |
| Single in-memory process, no persistence | Everything is lost on a crash; there is no recovery point. |
| No locking around authorization decisions | Two concurrent authorizations can both see the same available balance and overspend it. |
| No idempotency on event IDs | Replaying a credit twice books it twice. Only authorization IDs are checked for duplicates. |
| Single-sided entries, no double-entry or GL accounts | Fee income, interest expense and settlement suspense have no other side; the ledger cannot be reconciled to the general ledger. |
| Debits always accepted, no overdraft limit | Accounts can go negative without limit; only authorizations check the balance. |
| Business days are integers | No UAE weekend, public holidays, cut-off times or time zone. Value dates on non-business days are undefined. |
| Fee only priced in AED, no FX, no VAT | Foreign-currency accounts can't be charged; fee caps and VAT on fees are not applied. |
| Interest is a flat daily rate | No day-count convention, rate changes, tiers or minimum balance. It is also conventional only: Islamic accounts (profit sharing, no interest) are not modelled. |
| Fee waivers are automatic | A real bank would usually route waivers through an operations or approval step, with reason codes. |
| No hold expiry, void, incremental or multi-capture | See section 3: money can be blocked indefinitely and real clearing patterns are rejected. |
| No merchant data on authorizations | Expiry, tolerance and disputes cannot vary by merchant type (Q2). |
| No disputes or chargebacks | A customer cannot contest a settled amount; a refund is a bare reversal not linked to any case (Q4). |
| AuthorizationBook accepts any transition | A bug in a caller other than the Processor could revive a settled hold (Q5). |
| Interest capitalization runs once | Running it again would credit the full amount a second time instead of only the difference; a back-dated entry after capitalization needs an adjustment entry, which does not exist. |
| Late events produce a warning only | Reports already printed for earlier days are not restated. |
| No actor or reason on entries | No audit trail of who made a correction or why; maker-checker is impossible. |
| Balances are computed by full scan | Fine for one window; see section 1. |
| One currency per account | Multi-currency accounts and sub-ledgers are out of scope. |
| Rejected events are recorded, never retried | No dead-letter queue or operational workflow for errors such as an unknown authorization. |
| Rounding mode and the cumulative-rounding choice made by me | Both need sign-off from finance, because they decide which day's statement shows an extra 0.01. |
| No access control, PII handling or encryption | Not production-safe in any environment holding customer data. |

## Sources

- CBUAE Consumer Protection Standards (Circular No. 8/2020), CBUAE rulebook: <https://rulebook.centralbank.ae/en/entiresection/44>
- CBUAE Consumer Protection Standards, account fees during a blocked account: <https://cbuae.thomsonreuters.com/node/1374>
- Maximum fees annexure, as amended: <https://cbuae.thomsonreuters.com/node/4068>
- UAE AML/CFT record-keeping, at least five years (Al Tamimi, 2026): <https://www.tamimi.com/law-update/general/articles/the-uaes-aml-framework-navigating-a-new-era-of-financial-crime-compliance-in-2026>
