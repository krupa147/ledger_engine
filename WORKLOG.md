# WORKLOG

Timestamps are local time (IST, UTC+05:30). One row per session or decision:
what I did, what I found, what I decided or dropped, and why.

| When | What |
| --- | --- |
| 2026-12-13 00:08 | Started ledger_engine. Building it step by step with Claude, following the architecture worked out earlier (bitemporal append-only ledger, integer minor units, separate authorization book). First commit: skeleton only (README stub, .gitignore, this log). Next: Currency and Money. |
| 2026-12-13 00:10 | Added Currency (AED 2 dp, BHD 3 dp registry), Money as an Integer count of minor units, and one half-even rounding function. Parsing refuses extra decimals (BHD 3.3334 is an error, not a silent round) and arithmetic refuses mixed currencies. Dropped Float (0.10 isn't exact) and BigDecimal (precision drifts per call site). 7 unit tests pass. Next: Allocator. |
