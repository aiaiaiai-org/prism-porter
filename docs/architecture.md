# Prism Porter architecture

Prism Porter is the transport-neutral presentation capability in the Prism ecosystem. In the target topology it returns its result to Prism Hub, and Prism Publish is the only target outbound provider transport, including channel replies. Synchronous UI responses are returned through Hub rather than published; Porter never needs the access token temporarily handled by Hub and Publish. It converts a Hub-selected artifact plus route policy into a deterministic presentation and a context-bound delivery intent. It is not the Prism orchestrator, not a transport client, not a mail source, and not an AI runtime.

The dependency direction is:

```text
Prism Hub
   │
   ├── artifact envelope
   └── route policy
          │
          ▼
     Prism Porter
       ├── renderer
       ├── logical context
       └── lossless chunking
          │
          ▼
    DeliveryIntent
          │
          ▼
 back to Prism Hub; the transport adapter is owned elsewhere
```

## Ownership

Porter owns artifact-to-route resolution, deterministic presentation, delivery-intent construction, and transport-neutral chunking.

Porter does not own workflow orchestration, schedules, source ingestion, user identity, delivery checkpoints, transport credentials, retries against concrete providers, or Telegram chat/thread coordinates.

`LogicalContext` names a Prism-owned destination such as a workspace and channel. A transport binding such as Telegram `chat_id` / `message_thread_id` is resolved outside Porter.

## Determinism and provenance

The same artifact, route policy, renderer version, and chunk size produce the same presentation, ordered chunks, and idempotency key. Renderers may display only factual fields present in their input artifact; they must not invent missing values.

Chunking is lossless. Concatenating chunk text in `position` order reconstructs the exact presentation text. Chunk position and total count are metadata, not transport-specific markup.

## Initial renderers

- `mail.digest` accepts `prism-mail.digest.v1` and the current Hub aggregate `prism-hub.mail-digests.v1`.
- `mail.invitation` accepts `prism-mail.invitation.v1` and omits optional fields that are absent from the artifact.
- `signal.alert` accepts `prism-hub.signal-alert.v1` and renders it in Ukrainian (see below).
- `trading.lead-opening` accepts `trading-lab.lead-opening.v1` and `v2` and renders a paper observation of an OKX lead opening. v2 adds the trader's stake (any part OKX hides is left out), the entry price a follower could have had at the moment of the signal with its slippage against the trader's own entry, and the trader's record (a verdict and the numbers it rests on). The card contains observation facts and carries no order instructions. The owner reference stays in Market.
- Every trading lead card may carry `trader`, the lab's trader entity — `{id, name, avatar, identities: [{venue, code}]}`, gathered from any source and tied to no venue — and `owner_label`, the name this owner gave the trader. The card names the trader by `owner_label`, else the entity's `name`, with the short code; `avatar` (OKX's image host only) becomes the preview. Anything malformed fails closed.
- `trading.lead-close` accepts `trading-lab.lead-close.v1` and `v2`: the trader's result on the price and, approximately, on his margin, what a follower acting on the lab's signals would have made after fees (or why that is unknown), the holding time and the trader's record. v2 adds `at_delivery` (`{mark_price, observed_at}` or `null`), the price when the opening reached that owner; the card then shows the path entry → at delivery → exit, each step marked 🔝 (moved for the trader), ⬇️ (against), ⏬ (1% or more against) or ↕️ (within 0.1%), and the close 📈 or 📉 by the trader's result.
- `trading.lead-close-post` accepts the same payloads as `trading.lead-close` and renders one public social post: the simulated follower result, the trader's prices and the holding time, labelled as a simulation and as one chosen case. It shows neither the trader nor `owner_label`, has no preview, and refuses a close whose follower result was not measured. It fits a 500-character channel. Which closes deserve a post is Hub's decision, not Porter's.
- `trading.lead-loss-streak` accepts `trading-lab.lead-loss-streak.v1`: how many losing closes in a row, their results newest first and the trader's record.
- `trading.trader-trades` accepts `trading-lab.trader-trades.v1`: one page (at most 20) of a lead trader's closed trades under the filter (`instrument` or its base, `side`, `since` 7d/30d/90d) and a summary of every trade the filter admits. Each line: OKX's close time, side, asset and leverage, entry → exit, the trader's result unlevered and on the margin, and the follower's simulated result or «не оцінено». The page must already be newest close first; Porter refuses one it would have to reorder and never sorts or drops a trade. `next_before` only adds «Далі старіші угоди»; the cursor itself stays with the client.
- All three read their payload strictly: unknown keys, malformed numbers, an entry price without a fresh quote, a follower result together with the reason for its absence, or times that disagree fail with `InvalidArtifact`.
- `signal.board` and `signal.status` accept `prism-hub.signal-board.v1` and `prism-hub.signal-status.v1`: one person's live board of an attack and the status line above it (see below).

## Transactional identity email (ephemeral API)

The `PrismPorter::Rendering::IdentityEmailRenderer` is a separate, **in-process** presentation API for `identity.email-challenge.v1` (intent: `verify_email`, `sign_in`, `link_email`, or `recover`; locales `uk`/`en`). This is **not** a normal `DeliveryIntent`. The CLI and its routing registry must not accept OTP-bearing identity artifacts, because they serialize presentation text and can persist or log one-time secrets.

The renderer receives a **server-verified** `client_id` and an Identity-issued 6–8-digit code. Its constructor requires an explicit allowlist of clients, each with a configured `from` and product `brand`. It rejects unknown clients, schema versions, intents, locales, malformed codes, and unsafe mail headers. Example **unprovisioned** sender options are `prism@aiaiaiai.org` and `n-reply@nilx.one`; these examples do not establish the right to transmit email from those domains.

The returned immutable message contains `from`, `subject`, and plain-text `body`. It must be handed **immediately** to an Identity-owned transactional email transport; do not serialize, enqueue, cache, log, or put it into Hub's delivery artifacts. `inspect` is redacted to reduce accidental logging, but it does **not** prevent intentional reads of `body`. A secure transient delivery path remains a required integration before this renderer can support production authentication.

Porter does **not** generate, store, expire, validate, or consume challenges, select the recipient mailbox, verify sender-domain DNS (SPF/DKIM/DMARC), authorize SMTP/API credentials, perform delivery/retry policy, or issue user sessions. Those are responsibilities of Identity and its email adapter. Avoid introducing a dependency on Prism Hub for a critical login path.

## `signal.alert`

An alert, or the retraction of one, about a report from an unofficial source. The payload is checked field by field; a value the renderer does not know (an event, hazard class, kind, likelihood, a link that is not a `https://t.me/` address, a control character in a place name) fails with `InvalidArtifact` instead of being printed.

| Field | Meaning |
| --- | --- |
| `event` | `alert` or `retraction` |
| `hazard` | `class` (`drone`, `bomb`, `missile`) and `kinds` (`air.*`) |
| `place.name` | display name, or `null` |
| `proximity` | `target`, or `nearby` (passing or near the place) |
| `likelihood` | `moderate`, `high`, or `null`; omitted from the text when `null` |
| `sources` | up to three reports: `source_id`, `url`, `observed_at` |
| `event_at`, `event_url` | when the source made the statement this message is about, and its link |
| `still_active` | for a retraction, other reports of the same class that still cover the person |

Rules the text keeps:

- The recipient does not see source names, IDs, channels, or original post links. The validated
  artifact retains provenance internally.
- No message repeats that the service is unofficial: the bot says so once, when the person starts.
- The event update time is shown in Ukraine's local time, computed from its UTC instant with the EU daylight-saving rule, independently of the machine clock.
- An alert never says a threat has ended, and the artifact's `valid_until` is not shown: an expiry is not an all-clear.
- A retraction says a prior report was withdrawn, without attributing it to a named provider, and
  lists other reports that still apply. It never says the threat is over or the place is safe.
- The person's position is not in the artifact and never in the text.

## `signal.board` and `signal.status`

During an attack a person keeps two messages instead of one per report. The hub decides what they hold and when the status rings; Porter only writes the words. Both are checked like `signal.alert`: an unknown kind, level, count, source, or a control character in a name fails with `InvalidArtifact`.

`signal.board` lists the objects the sources reported for the person, built by the hub from Prism Signal tracks:

| Field | Meaning |
| --- | --- |
| `since`, `as_of` | the attack's first report (`null` before any), and when the board was built |
| `level` | optional: `here`, `region`, or `quiet`, for the headline; derived from `entries` when absent |
| `position_at` | optional: when the person's position was last set, sent only when it may be old |
| `entries` | `level` (`here`: the person's zone; `region`: their oblast), `kind` (`air.*`), `count` (objects, or `null` when no source said how many), `place`, `target`, `last_seen_at`, `source` (`@channel`, checked and kept for audit, never shown), `quiet` (live but no news) |
| `quiet` | objects with no news for a long time: shown apart, never as ended |
| `ended` | how many objects were shot down or called off |

The hub keeps one board per person, pinned and edited, so it never goes away. Its headline says how close the danger is (🔴 your zone, 🟠 your oblast). Between attacks it says there are no new reports, when the last attack ran and how many objects in it ended, and, given `position_at`, reminds the person to refresh an old position. It never says a place is safe.

`signal.status` is `level` `here`, `region`, or `quiet`, with the hazards at each level. A quiet status says the sources went quiet, never that a place is safe, and, when the hub passes `position_at`, reminds the person to refresh an old position (`в суботу о 12:34`).

AI is not required for routing, rendering, or correctness.

<!-- © 2026 aiaiaiai · aiaiaiai.org -->
