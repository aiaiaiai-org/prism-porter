# Trading weekly digest

The Prism artifact kind is `trading.weekly-digest`; its JSON payload uses
`schema_version: "prism.trading-weekly-digest.v1"`. Trading Lab is the initial
producer, not the delivery authority.

- `window`: `from` inclusive, `to` exclusive, UTC timestamps precisely seven days apart.
- `source`: `okx_public_closed_swap_positions`. `candidates`: the size of the explicit cohort, 1–10.
- `traders`: up to three ranked objects with `unique_code`, `closed_count` and positive decimal string `pnl_usdt`. The number is a trader's reported closed result, not a follower's result.
- `omitted_traders`: unique candidate identifiers and `reason`, one of
  `partial_history`, `missing_pnl`, `upstream_unavailable`.
- `news`: up to three reviewed items with `title`, HTTPS `url` and `published_at` inside the window.

Porter renders plain text. Hub supplies the logical route and delivery policy.
The recipient's follow state and callbacks belong to Market Bot, not this
artifact. A preview artifact grants no permission to broadcast.

## v2

`schema_version: "prism.trading-weekly-digest.v2"`, `source: "okx_public_lead_traders"`.
The producer chooses a cohort itself and ranks it twice; v1 stays supported.

- `window`: as in v1.
- `cohort`: the number of traders considered, 1–50. `unavailable`: how many of them OKX gave no data for.
- `best`: up to three traders, in non-increasing order of `pnl_ratio`, OKX's own seven-day return
  (a positive decimal string; `0.2169` renders as `+21.69%`), with its `pnl_usdt` (a signed decimal string)
  and `as_of`, the UTC time of OKX's latest daily value, not later than `window.to`.
- `active`: up to three traders, in non-increasing order of `closed_count`, the positions closed in the window.
  `complete: false` means the public history was not read to its end, so the count is a lower bound and renders as `300+`.
- `news`: as in v1.

Porter checks the order it receives and refuses one it would have to correct; it never ranks or drops a trader.

<!-- © 2026 aiaiaiai · aiaiaiai.org -->
