# AMBIGUITIES

Every place the brief could reasonably be read two ways, the reading chosen,
and the questions still open.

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
