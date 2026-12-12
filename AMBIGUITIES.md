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
