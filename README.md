# prism-porter

Provider-neutral Prism artifact routing and presentation.

Prism Porter turns a versioned artifact into a deterministic, context-bound `DeliveryIntent`. It deliberately stops before concrete transport delivery: Prism Hub owns orchestration and logical-context bindings, while transport adapters such as Prism Bot own provider APIs and credentials.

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
