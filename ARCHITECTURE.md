# Architecture: v2

This is the map for engineers joining the project. It describes the **target
architecture of Budget Audit 2.0.0**. It deliberately does not track what is
built yet: see [`PROGRESS.md`](PROGRESS.md) for that, and the
[build handout](docs/Budget%20Audit%20v2.0.0%20-%20Build%20Handout.md) for the
order of work.

Companion docs: [`BA_V2_vision.md`](BA_V2_vision.md) (why),
[`KEY_MANAGEMENT.md`](KEY_MANAGEMENT.md) (keys),
[`BACKEND_OVERVIEW.md`](BACKEND_OVERVIEW.md) (server),
[`docs/DECISIONS.md`](docs/DECISIONS.md), [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md),
[`PROGRESS.md`](PROGRESS.md).

## 1. What v2 is

Budget Audit answers one question: **where did my money go, and how does it
compare with my budget?**

v2 is a privacy-first, offline-first, multi-device budgeting app. Financial data
is encrypted on the device before it leaves it. The server handles identity,
access and storage, and never needs to understand the data.

The design balances **availability** (it works offline, and across several
devices) against **security** (end-to-end encryption, with recovery paths that
do not weaken it).

Principles that shape every decision:

| Principle | Consequence in the architecture |
| --- | --- |
| End-to-end encryption | The server stores ciphertext only. |
| One vault per user | The vault is the encryption, sync and ownership boundary. Never shared. |
| Authentication is not decryption | Supabase proves identity. Only the DEK unlocks data. |
| Offline-first | All features except sync and rule updates work with no network. |
| Expenditure only | Money in is not stored. Saving is an outflow into an `is_saving` category (Set aside). |
| Derive, never store totals | Spend vs budget is computed at read time. |
| Rules are data | One engine interprets JSON rules, with no per-bank parser classes. |

## 2. Start here

| If you are changing… | Start at… |
| --- | --- |
| App startup or routing | [`lib/main.dart`](lib/main.dart), [`lib/v2/app/v2_app.dart`](lib/v2/app/v2_app.dart) |
| v2 screens and navigation shell | [`lib/v2/features/`](lib/v2/features/), [`lib/v2/app/v2_shell.dart`](lib/v2/app/v2_shell.dart) |
| Importing a statement | [`lib/v2/services/import_service.dart`](lib/v2/services/import_service.dart), [`lib/v2/adapters/`](lib/v2/adapters/), [`assets/rules/`](assets/rules/) |
| Parsing, money, reconciliation, reports, insights | [`packages/ba_core/lib/`](packages/ba_core/lib/) |
| SQLite schema, DAOs, v1 migration | [`packages/ba_data/lib/`](packages/ba_data/lib/) |
| Setup and local app state | [`lib/v2/services/setup/`](lib/v2/services/setup/), [`lib/v2/app/v2_store.dart`](lib/v2/app/v2_store.dart) |
| Design tokens and shared widgets | [`lib/v2/design/`](lib/v2/design/) |
| Crypto primitives and key hierarchy | `packages/ba_crypto/` |
| Sign-in, unlock, recovery | `lib/v2/features/account/`, `lib/v2/features/security/`, `lib/v2/remote/` |
| Chunking, merge, sync | `packages/ba_core/lib/sync/`, `lib/v2/services/sync/` |
| Remote rule updates | `packages/ba_core/lib/rules/bundle/`, `lib/v2/rules/`, `tool/rules/` |
| Device pairing and revocation | `lib/v2/features/devices/`, `packages/ba_crypto/lib/device/` |
| Server schema and policies | `supabase/migrations/`, `supabase/tests/` |
| Tests | [`test/v2/`](test/v2/), [`packages/ba_core/test/`](packages/ba_core/test/), [`packages/ba_data/test/`](packages/ba_data/test/) |

## 3. System shape

Three planes. The control plane and data plane are separate on purpose.

- **Client (trusted).** Parsing, the local SQLite database, all encryption and
  decryption, key handling, sync logic and every screen.
- **Supabase (control plane).** Auth, Row Level Security, vault and key metadata,
  chunk version bookkeeping. **There is no custom server.**
- **Storage (data plane).** A private Supabase Storage bucket for encrypted
  chunks, and a separate public static host for signed rule bundles.

```mermaid
flowchart LR
  subgraph Client["Client device (trusted)"]
    UI["lib/v2 screens"] --> Svc["v2 services"]
    Svc --> Data["ba_data: SQLite"]
    Svc --> Core["ba_core: domain logic"]
    Svc --> Crypto["ba_crypto: keys + AES-GCM"]
    Svc --> Sync["SyncService + ChunkTransport"]
  end
  subgraph SB["Supabase (control plane)"]
    Auth["Auth (JWT)"]
    PG[("Postgres + RLS: vaults, wrapped_keys, devices, sync_metadata")]
    Fn["confirm_chunk()"]
  end
  subgraph Store["Data plane"]
    Bucket[("Private bucket vault-chunks: ciphertext")]
    Rules[("Public static host: signed rules bundle")]
  end
  Sync -- JWT --> Auth
  Sync -- RLS-checked --> PG
  Sync --> Fn
  Sync -- ciphertext --> Bucket
  Svc -- "unauthenticated, verified by signature" --> Rules
```

Moving chunk storage to Cloudflare R2 later means writing a second
`ChunkTransport`. Chunking, encryption and merge do not change. R2 would need a
Worker or Edge Function to sign requests.

## 4. Package boundaries

| Component | Owns | Dependency rule |
| --- | --- | --- |
| `packages/ba_core` | Pure Dart: money, parser engine, rules, reconciler, reports, insights, rule bundle verification, chunker, merge engine, `ChunkTransport` interface | No Flutter, Drift or PDF dependency |
| `packages/ba_data` | Drift v2 schema, DAOs, v1 migrator | May depend on `ba_core` |
| `packages/ba_crypto` | AES-GCM, Argon2id, X25519, HKDF, Ed25519, key hierarchy, device wrapping | Depends on nothing else of ours |
| `lib/v2` | UI, routing, platform adapters (the PDF library lives only here), services, remote (Supabase) code | May use the packages. Domain logic stays out of widgets |
| `lib/` outside `v2/` | Retained v1 app, until it is removed | Keep v1 and v2 changes separate |

Dependencies point down only: `lib/v2` → `ba_data` → `ba_core`. `ba_core` never
imports Flutter or Drift. Drift's generated `*.g.dart` files are output. Edit the
schema and regenerate.

## 5. Runtime shape

`lib/main.dart` selects v2 by default (`USE_V2=true`). `--dart-define=USE_V2=false`
starts the retained v1 app.

```mermaid
flowchart TD
  Main["lib/main.dart"] --> V2["V2Application"]
  V2 --> Store["V2Store"]
  Store --> Setup["SetupService"]
  Store --> DB["ba_data: Drift / SQLite"]
  Store --> Cutover["V1Cutover: backup, then migrate"]
  Store --> Auth["AuthGateway + Vault unlock"]
  Store --> SyncSvc["SyncService"]
  V2 --> Router["go_router + V2Shell"]
  Router --> Screens["Onboarding · Home · Import · Budget · Categories · Analysis · Transactions · Settings"]
  Screens --> Services["v2 services and adapters"]
  Services --> DB
  DB --> Core["ba_core: reports and insights"]
```

Pages render state and delegate to services and store APIs.

## 6. Statement import path

```mermaid
flowchart LR
  File["PDF / CSV / OFX"] --> Adapter["v2 adapters"]
  Adapter --> Extract["ba_core extractors"]
  Extract --> Rules["RuleEngine + rules"]
  Rules --> Rows["ParsedRow list"]
  Rows --> Reconcile["Reconciler: full / partial / none"]
  Reconcile --> Import["ImportService"]
  Import --> DB["ba_data / SQLite"]
  DB --> Reports["ReportBuilder"]
  Reports --> UI["v2 screens"]
```

Three stages: an **extractor** (`pdf_words`, `csv`, `ofx`), the **interpreter**
that applies one JSON rule, and the **reconciler**. A silently wrong parse fails
loudly. Inflows are parsed for reconciliation, then dropped. The receipt number
or `FITID` becomes `source_ref`, which deduplicates re-imports. PDF text
positioning is adapted in `lib/v2/adapters/` using Syncfusion.

### Rule updates

Rules ship bundled with the app and can be refreshed without an app release:

1. `RulesSource` layers: bundled asset → cache directory → remote URL.
2. A bundle is signed. The verifier rejects tampered or downgraded bundles and
   checks `rule_version` and `engine_min`.
3. The host is untrusted, so the signature is the trust anchor.
4. If a rule fails (a bank changed its header), `ImportService` falls back to a
   newer bundle. An opt-in failure-report queue is kept locally until an
   endpoint is chosen.

## 7. Local data model

Separate file `budget_audit_v2.sqlite` in the application-support directory. v1's
`budget_audit/db.sqlite` is only ever read, never written.

- UUID v4 primary keys, integer minor-unit money (never a double), soft deletes,
  `updated_at` (UTC epoch ms) on every table.
- Tables: `groups`, `categories`, `vendors`, `vendor_defaults`, `transactions`,
  `budgets`, `budget_lines`, `sync_state`, `meta`.
- A **budget** is immutable. Editing creates a new budget with `supersedes_id`
  and a later `effective_from`. The active budget for a date is the non-archived
  one with the greatest `effective_from` on or before it.
- Spend in a category the active budget omits is reported as **unbudgeted**.
  `is_saving` categories count as **Set aside**, never **Spent**.
- A transaction's sync chunk is `tx:YYYY-MM`. Everything else is in the
  `config` chunk. `sync_state` tracks `base_version` and `dirty` per chunk.

Vocabulary: UI says **Category**, never Account. v1 mapping: v1 Category →
Group, v1 Account → Category, Template → Budget.

Schema source of truth: the Drift tables in
[`packages/ba_data/lib/schema/`](packages/ba_data/lib/schema/).
[`SCHEMA.md`](SCHEMA.md) documents the older v1 model.

### V1 cutover

`V2Store.open()` loads insight templates and runs `V1Cutover`: it finds the
legacy file, makes a timestamped backup beside the v2 data, then migrates
idempotently. It never opens v1 for write.

## 8. Security and key architecture

Full detail in [`KEY_MANAGEMENT.md`](KEY_MANAGEMENT.md).

```mermaid
flowchart TD
  subgraph Client["Client device"]
    DEK["Random 256-bit DEK"]
    P["Password key: Argon2id"]
    R["Recovery key: Argon2id over 12-word BIP-39 phrase"]
    D["Device key: ephemeral X25519 + HKDF + AES-GCM"]
    DEK --> P & R & D
  end
  subgraph Server["Supabase wrapped_keys"]
    W[("wrap_method: password | recovery_phrase | device:uuid")]
  end
  P -- ciphertext only --> W
  R -- ciphertext only --> W
  D -- ciphertext only --> W
```

- The **DEK** is random and encrypts every chunk with AES-256-GCM. It is never
  derived from a password. Each encryption uses a fresh random 96-bit nonce,
  with chunk id and schema version as associated data.
- **Changing the password re-wraps the same DEK.** Data is not re-encrypted.
- **Unlock:** sign in, fetch the `password` row, derive, unwrap. The DEK is
  cached in platform secure storage, with an optional "require password on
  launch".
- **Recovery:** the 12-word phrase unwraps the DEK, then a new password re-wraps
  it. The phrase is shown once, confirmed by re-entering selected words, and
  never stored.
- **Add a device:** new device shows its public key as a QR code (copy-paste on
  desktops). An existing device wraps the DEK to it and uploads a
  `device:<uuid>` row. The server only sees ciphertext.
- **Revoke a device:** stops future downloads but cannot erase a DEK it already
  held. Real revocation is **DEK rotation**: new DEK, re-encrypt all chunks,
  re-wrap for every remaining method.
- If the password, the phrase and every device are lost, data is unrecoverable.
  This is explained at setup.
- Local-only use stays fully supported. An account is an optional upgrade, and
  existing local data is adopted into the vault by storing `vault_id`, with no
  upload.
- Never log keys, phrases, tokens or transaction text. The service-role key never
  appears in the app. Secrets arrive as build-time defines (`SUPABASE_URL`,
  `SUPABASE_ANON_KEY`, `RULES_BUNDLE_URL`, `RULES_PUBLIC_KEY`).

## 9. Backend

Authorization lives in Postgres. A client bug cannot read another user's rows.

| Table | Purpose | Client may |
| --- | --- | --- |
| `vaults` | One row per user, created by a signup trigger | select, delete |
| `wrapped_keys` | Encrypted DEK copies, one per unlock method | full CRUD on own vault |
| `devices` | Device public keys, `revoked_at` | full CRUD on own vault |
| `sync_metadata` | Version and object key per chunk | select; write via `confirm_chunk` |

- RLS on all four tables: the row's vault must have `owner_id = auth.uid()`.
- `storage.objects` policy on the private `vault-chunks` bucket: only objects
  whose first folder is a vault the caller owns.
- Migrations in `supabase/migrations/` are the source of truth. Never change the
  schema from the dashboard.
- Later server functions: an Edge Function `delete-account`, an optional orphan
  sweeper, and a failure-report endpoint.

### What the server can and cannot see

| Can see | Cannot see |
| --- | --- |
| Email, vault id, wrapped keys, KDF parameters | Passwords, phrase, DEK |
| Chunk ids, versions, sizes, timestamps | Transactions, vendors, categories, budgets |
| Device public keys and names | Device private keys |

Accepted leakage for 2.0.0: chunk ids like `tx:2026-11` reveal which months
have data. Opaque HMAC-derived chunk ids are a possible later fix.

## 10. Sync

Data syncs as encrypted **chunks**: one per month of transactions plus one
`config` chunk. Editing a record marks only its chunk dirty.

```mermaid
sequenceDiagram
  participant A as Device (base v4)
  participant S as Storage
  participant F as confirm_chunk (Postgres)
  A->>A: Encrypt chunk locally
  A->>S: Upload to vault_id/chunk_id/random-uuid
  A->>F: confirm(base_version=4, object_key, device)
  alt version still 4
    F-->>A: new version 5
    A->>S: Delete superseded object
  else stale (version_conflict)
    F-->>A: conflict
    A->>S: Delete orphan, download winner
    A->>A: Merge, then retry
  end
```

- **Merge rule, one for every table:** union by `id`, later `updated_at` wins,
  `deleted_at` counts as an edit. Ordinary conflicts never prompt the user.
- **Optimistic locking:** `confirm_chunk` is an atomic compare-and-swap, so
  there are no silent overwrites.
- Random object keys mean a crashed upload never blocks a later one.
- `ChunkTransport` (`fetchManifest`, `download`, `uploadAndCommit`) is the seam
  between sync logic and Supabase. Chunker, encryption and `MergeEngine` are pure
  and live in `ba_core`.
- **Restore on a clean install:** sign in, unlock, pull the manifest, download
  and decrypt every chunk.

## 11. Screens

Navigation: **Home** (Spent, Set aside, remaining, top categories, unbudgeted
callout), **Import** (validate, preview, assign with vendor-default suggestions,
confirm, reconciliation level), **Budget** (view active, new version, copy
previous, blank / copy last / 50-30-20 starting shapes), **Categories**,
**Analysis**, **Transactions**, **Settings** (currency, export, Security, Devices,
Sync status, account deletion). Every screen has an empty
state, and errors are plain language.

## 12. Future seam: loose coupling between budget mates

Households and partners are **out of scope for 2.0.0**, but the architecture
leaves room for them without compromising the one-vault rule:

- Vaults are never shared. Leaving a shared vault cannot be made clean under
  end-to-end encryption.
- The intended model is an **exchange of encrypted aggregate reports** between
  separate vaults. Each person keeps their own data and keys and shares only a
  derived `Report`.
- The seams are the pure `Report` object, `is_saving` categories,
  `vendor_defaults` and the rule format. None should need a schema change.

Also out of scope: income tracking, savings goals, LLM categorisation, OCR of
scanned statements, multi-currency.

## 13. Visual references

The design files are mockups, not screenshots of shipped UI. Follow the
the code and build-plan scope for real behaviour.

![Home screen design reference (mockup)](docs/design/home/stitch_budget_audit_design_system/home_november_2026_desktop/screen.png)

More in [`docs/design/`](docs/design/).