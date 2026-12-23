# prism-porter

Provider-neutral Prism artifact routing and presentation.

Prism Porter turns a versioned artifact into a deterministic, context-bound `DeliveryIntent`. It deliberately stops before concrete transport delivery: Prism Hub owns orchestration and logical-context bindings.

## Ecosystem role: deterministic transformation (target)

The [canonical Prism ecosystem contract](https://github.com/aiaiaiai-org/prism/blob/master/docs/ecosystem.md) describes the intended Hub-mediated topology.

- Hub supplies a versioned artifact, explicit route/render policy and context. Porter validates the artifact and renders its factual fields deterministically; it never invents an observation, result, or authorization.
- Porter returns the presentation, ordered chunks and/or `DeliveryIntent` to Hub, not directly to a bot, client, Signal, Publish, or a provider.
- Hub orchestrates subsequent processing, rechecks signed AIS grants locally and obtains any authorized provider access token from AIS for the reserved operation. Hub and Publish alone handle the token in transient trusted memory; only Publish executes the provider request, including bot channel replies. Porter must not receive those credentials, own delivery receipts, or execute external publication.

The existing deterministic rendering and routing APIs remain supported; Telegram delivery by the legacy bot adapter is transitional. In the target topology Publish handles outbound provider execution for Threads and, after a separate migration, Telegram. The existing isolated, ephemeral identity challenge renderer remains a specialized current API, not a new Prism operational path. These roles do not assert that the target integrations are already deployed.

Current bootstrap supports:

- immutable `ArtifactEnvelope` and `LogicalContext` values;
- exact `RoutePolicy` resolution;
- deterministic `mail.digest` rendering for `prism-mail.digest.v1` and `prism-hub.mail-digests.v1`;
- deterministic `mail.invitation` rendering for `prism-mail.invitation.v1`;
- **ephemeral** `identity.email-challenge.v1` rendering for client-scoped identity verification, link, sign-in, and recovery emails (not exposed through the serializable CLI/DeliveryIntent);
- deterministic `signal.alert` rendering in Ukrainian for `prism-hub.signal-alert.v1`;
- `signal.board` and `signal.status`: one person's live board of an attack and its status line;
- Ukrainian plain-text cards for paper OKX lead news from Trading Lab: openings (`trading.lead-opening`, `trading-lab.lead-opening.v1` and `v2` with the trader's stake, the entry a follower could have had and the trader's record), confirmed closes (`trading.lead-close`, v2 with the price path entry → at delivery → exit; the same close as a public social post, `trading.lead-close-post`), losing streaks (`trading.lead-loss-streak`) and pages of a trader's closed trades, newest first (`trading.trader-trades`);
- transient PCM WAV to Ogg/Opus voice presentation via an explicit delivery profile;
- lossless transport-neutral chunking with position metadata;
- stable delivery idempotency keys;
- typed fail-closed errors.

See [`docs/architecture.md`](docs/architecture.md) for the ownership boundary.

<!-- © 2026 aiaiaiai · aiaiaiai.org -->
