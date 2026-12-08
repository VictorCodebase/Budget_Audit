# Budget Audit

**A Flutter budgeting app for turning bank statements into a clear view of
spending versus budget.** The v2 app is in alpha (`2.0.0-alpha.5`); platform
validation and planned capabilities are still in progress.

## What the project demonstrates

| Skill area | Evidence in this repository |
| --- | --- |
| Flutter app architecture | Multi-platform app, Provider, `go_router`, responsive v2 feature screens |
| Domain-oriented Dart | `ba_core` separates parsing, money, reconciliation, reports and insights from Flutter |
| Data engineering | `ba_data` uses Drift/SQLite, schema migrations, DAOs and a v1 data migrator |
| Extensible import pipeline | PDF/CSV/OFX import, a shared rule engine, bank rules as assets, reconciliation and duplicate detection |
| Quality practices | Unit, widget and fixture/golden tests across the app and Dart packages |
| Product and UI craft | Onboarding, reusable design components, light/dark themes and documented design references |

These are capabilities represented in the code—not a claim that every planned
v2 feature is complete. In particular, account security and encrypted sync are
planned work; see the [build handout](docs/Budget%20Audit%20v2.0.0%20-%20Build%20Handout.md).

## How it fits together

```mermaid
flowchart LR
  Statement["PDF / CSV / OFX"] --> Import["Rules + reconciliation"]
  Import --> Local["Drift / SQLite"]
  Local --> Budget["Budget and categories"]
  Local --> Analysis["Reports and insights"]
  Budget --> App["Flutter v2 app"]
  Analysis --> App
```

For the architectural map and “where do I start?” guide, see
[`ARCHITECTURE.md`](ARCHITECTURE.md). The design mockups and guidance are in
[`docs/design/`](docs/design/); they are references, not screenshots of the
current app.

## Run locally

**Prerequisites:** Flutter 3.44.8 (the release workflow version), Dart 3.12 or
later, and Git. The app's declared Dart constraint is `>=3.12.0 <4.0.0`.

```bash
git clone https://github.com/VictorCodebase/Budget_Audit.git
cd Budget_Audit
flutter pub get
```

Run on a connected device or supported desktop target:

```bash
flutter run -d windows
# or: flutter run -d linux
# or: flutter run   # use a connected Android/iOS device
```

## Tests and generated database code

```bash
flutter test
```

For a package you change, run its analyzer and tests too:

```bash
cd packages/ba_core
dart analyze
dart test
```

Repeat for `packages/ba_data` or `packages/ba_crypto` when touched. If you change the Drift schema, edit the source under
`packages/ba_data/lib/schema/` and regenerate from that package:

```bash
cd packages/ba_data
dart run build_runner build --delete-conflicting-outputs
```

The analyzer has a recorded pre-existing baseline; contributors should report
the change in findings for their touched files rather than describing the
baseline as clean. See [`CONTRIBUTING.md`](CONTRIBUTING.md) for task fences,
gates and the pull-request process.

## Project map

| Path | Purpose |
| --- | --- |
| `lib/v2/` | Current Flutter app, screens, adapters, services and design system |
| `lib/` (outside `v2/`) | Retained v1 app |
| `packages/ba_core/` | Pure Dart domain and import logic |
| `packages/ba_data/` | SQLite schema, DAOs and migration |
| `packages/ba_crypto/` | Reserved crypto package; currently a skeleton |
| `assets/rules/` | Statement parsing rules |
| `test/`, `packages/*/test/` | App, fixture, widget and package tests |
| `docs/` | Build plan, decisions, known issues and design references |

`SCHEMA.md` describes the older v1 model. For v2, the source of truth is the
Drift schema in `packages/ba_data/lib/schema/`.
