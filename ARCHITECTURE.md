# Architecture: v2

This is a map for engineers joining the project. It describes the code that is
in the repository today; the [build handout](docs/Budget%20Audit%20v2.0.0%20-%20Build%20Handout.md)
describes the wider 2.0.0 plan.

## Start here

| If you are changing… | Start at… |
| --- | --- |
| App startup or routing | [`lib/main.dart`](lib/main.dart), [`lib/v2/app/v2_app.dart`](lib/v2/app/v2_app.dart) |
| v2 screens and navigation shell | [`lib/v2/features/`](lib/v2/features/), [`lib/v2/app/v2_shell.dart`](lib/v2/app/v2_shell.dart) |
| Importing a statement | [`lib/v2/services/import_service.dart`](lib/v2/services/import_service.dart), [`lib/v2/adapters/`](lib/v2/adapters/), [`assets/rules/`](assets/rules/) |
| Parsing, money, reconciliation, reports or insights | [`packages/ba_core/lib/`](packages/ba_core/lib/) |
| SQLite schema, DAOs or v1 migration | [`packages/ba_data/lib/`](packages/ba_data/lib/) |
| Setup and local app state | [`lib/v2/services/setup/`](lib/v2/services/setup/), [`lib/v2/app/v2_store.dart`](lib/v2/app/v2_store.dart) |
| v2 design tokens and shared widgets | [`lib/v2/design/`](lib/v2/design/) |
| Tests | [`test/v2/`](test/v2/), [`packages/ba_core/test/`](packages/ba_core/test/), [`packages/ba_data/test/`](packages/ba_data/test/) |

## Runtime shape

`lib/main.dart` selects v2 by default (`USE_V2=true`). Setting
`--dart-define=USE_V2=false` starts the retained v1 app instead.

```mermaid
flowchart TD
  Main["lib/main.dart"] --> V2["V2Application"]
  V2 --> Store["V2Store"]
  Store --> Setup["SetupService"]
  Store --> DB["ba_data: Drift / SQLite"]
  Store --> Cutover["V1Cutover: backup and migrate when needed"]
  V2 --> Router["go_router + V2Shell"]
  Router --> Screens["Onboarding · Home · Import · Budget · Categories · Analysis · Settings · Transactions"]
  Screens --> Services["v2 services and adapters"]
  Services --> Data["ba_data: DAOs / v2 schema"]
  Data --> Core["ba_core: domain logic and read models"]
```

### Statement import path

```mermaid
flowchart LR
  File["PDF / CSV / OFX"] --> Adapter["v2 adapters"]
  Adapter --> Extract["ba_core extractors"]
  Extract --> Rules["RuleEngine + assets/rules"]
  Rules --> Rows["Parsed rows"]
  Rows --> Reconcile["Reconciler"]
  Reconcile --> Import["ImportService"]
  Import --> DB["ba_data / SQLite"]
  DB --> Reports["Reports and insights"]
  Reports --> UI["v2 screens"]
```

PDF text positioning is adapted in `lib/v2/adapters/` using Syncfusion; CSV and
OFX extraction lives in `ba_core`. Rules are data under `assets/rules/`, not
bank-specific parser classes. The import service handles review choices,
category defaults, duplicate detection and persistence.

## Boundaries

| Component | Owns | Dependency rule |
| --- | --- | --- |
| `packages/ba_core` | Pure Dart domain types, parsers/rule engine, money, reconciliation, reports and insights | No Flutter, Drift or PDF dependency |
| `packages/ba_data` | Drift schema, persistence/DAOs and v1 migrator | May depend on `ba_core` |
| `packages/ba_crypto` | Reserved package for crypto primitives | Currently a skeleton; do not assume encrypted sync is implemented |
| `lib/v2` | Flutter UI, routing, platform adapters and app orchestration | May use `ba_data` and `ba_core`; keep domain logic out of widgets |
| `lib/` outside `v2/` | Retained v1 app | Keep v1 and v2 changes separate unless a task explicitly crosses the boundary |

Within v2, pages render state and delegate work to services/store APIs.
`ba_core` stays platform-independent so its behavior can be tested without
Flutter. Drift's generated `*.g.dart` files are generated output; edit the
schema and regenerate rather than hand-editing generated code.

## Local data and migration

`V2Store.open()` opens `budget_audit_v2.sqlite` in the platform application
support directory, loads insight templates, and runs `V1Cutover`. The cutover
looks for the legacy `budget_audit/db.sqlite`, creates a timestamped backup
before migration, and does not replace the v2 database with the v1 file.
Schema definitions and migrations live in
[`packages/ba_data/lib/schema/`](packages/ba_data/lib/schema/).

For schema details, read the current Drift tables and migrations first.
[`SCHEMA.md`](SCHEMA.md) documents the older v1 data model.

## Visual references

The design files are mockups and guidance, not screenshots of shipped UI.
Use them to understand intended layout and visual language; follow the
implemented services and build-plan scope for actual behavior.

![Home screen design reference (mockup)](docs/design/home/stitch_budget_audit_design_system/home_november_2026_desktop/screen.png)

More references and their interpretation notes are in [`docs/design/`](docs/design/).

## Current scope and known limits

The default entry point is v2, but this is an alpha project. The build handout
describes planned account, encryption and sync milestones; their presence in
the plan is not evidence that they are implemented. Check
[`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md) and
[`docs/DECISIONS.md`](docs/DECISIONS.md) before changing behavior with known
constraints or recorded design choices.
