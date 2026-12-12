# WORKLOG

Timestamps are local time (IST, UTC+05:30). One row per session or decision:
what I did, what I found, what I decided or dropped, and why.

| When | What |
| --- | --- |
| 2026-12-13 00:08 | Started ledger_engine. Building it step by step with Claude, following the architecture worked out earlier (bitemporal append-only ledger, integer minor units, separate authorization book). First commit: skeleton only (README stub, .gitignore, this log). Next: Currency and Money. |
| 2026-12-13 00:10 | Added Currency (AED 2 dp, BHD 3 dp registry), Money as an Integer count of minor units, and one half-even rounding function. Parsing refuses extra decimals (BHD 3.3334 is an error, not a silent round) and arithmetic refuses mixed currencies. Dropped Float (0.10 isn't exact) and BigDecimal (precision drifts per call site). 7 unit tests pass. Next: Allocator. |
| 2026-12-13 00:17 | Added Splitter (first called Allocator; renamed because "split" says what it does). Two jobs: split(amount, n) divides into n parts with leftover minor units on the last parts, so BHD 10.000 / 3 = 3.333, 3.333, 3.334 (never 3 x 3.334 = 10.002); cumulative(exact parts) rounds a running total and books the difference, so daily interest sums exactly to the rounded total (1.02, not the 1.03 that per-day rounding gives). Kept it free of ledger knowledge so it can be tested on numbers alone. Next: the append-only Book. |
