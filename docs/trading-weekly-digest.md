# Trading weekly digest v1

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

<!-- © 2026 aiaiaiai · aiaiaiai.org -->
