# Budget Audit v2.0.0 - Build Handout

This handout splits the v2 build into small numbered tasks. Do one task at a time, touch only the files that task allows, and stop when its done-when is true. If a task seems to need more than it allows, file a rescope note and wait. Do not widen the scope yourself.

## Preflight sanity check (updated 2026-11-28)

These findings are prerequisites, not optional cleanup:

1. **Baseline state ([KI-005](KNOWN_ISSUES.md#ki-005-existing-analyzer-debt)).** `flutter test` passes (12 existing tests) and `flutter build linux --debug` succeeds. `flutter analyze` is not green and currently reports 90 info issues on this Linux baseline. No task may treat analyzer debt as green. For tasks that do not change analyzer scope, require no additional issue count in the touched files. Strict zero-new-issue enforcement begins only after an owner-approved baseline-cleanup task.
2. **Baseline build scope ([KI-004](KNOWN_ISSUES.md#ki-004-windows-validation)).** The required Windows app gate cannot run on this Linux host. Record a Windows runner result before T4.7 completion, cutover, or release. A Linux debug build is useful extra validation but does not replace `flutter build windows --debug`. Windows validation is out of scope until T4.7.
3. **Integration baseline.** The repository is on `v2/integration`. The existing integration edits were committed at `0ff2638`; do not rely on a clean-worktree assumption while task branches and unrelated changes remain. One task branch per task, cut from `v2/integration`, remains the required process.
4. **Toolchain.** The project declares `environment: sdk >=3.0.0 <4.0.0`, but this handout is executable only with a compatible verified baseline: Flutter 3.44.8 and Dart 3.12.2 or newer. T0.2 must add/verify package SDK constraints instead of assuming every Dart 3.0 SDK can resolve selected dependencies.
5. **Statement fixtures ([KI-001](KNOWN_ISSUES.md#ki-001-m-pesa-paid-in-column)).** Redacted PDF fixtures exist under `test/fixtures/`, and matching redacted CSV/OFX exports exist under `test/golden/`. They are currently untracked, so T0.1 must bring the golden safety net into scope. Do not add real or invented transaction data. The M-PESA Paid In parser defect is not active in tasks outside T1.6 and its fixture-dependent follow-ups.
6. **Existing database path ([KI-002](KNOWN_ISSUES.md#ki-002-v1-data-preservation)).** V1 opens `budget_audit/db.sqlite` under `getApplicationSupportDirectory()`. T2.4 and T4.7 must use that exact path as read-only input. The v2 database is separate. V1 preservation is low priority and is not a blocker for parser, package, or data-package tasks before T2.4/T4.7.
7. **Supabase configuration ([KI-003](KNOWN_ISSUES.md#ki-003-supabase-project-setup)).** The owner already has a Supabase project. Configuration is out of scope until T6.1/T6.x and is not a blocker for earlier tasks. When account/sync tasks begin, use the existing dashboard project plus versioned CLI migrations, and require build-time `SUPABASE_URL` and `SUPABASE_ANON_KEY` values.
8. **New dependencies need resolution.** The root project does not currently contain `cryptography`, `cryptography_flutter`, `supabase_flutter`, `flutter_secure_storage`, or a BIP-39/QR package. T0.2/T6.x tasks must add only dependencies that belong in each package and update lockfiles through `flutter pub get`.
9. **Existing naming drift.** V1 uses "Account" in the database and UI, while v2 uses "Category". The migrator and v2 UI must maintain the explicit mapping in section 7.2; the user-facing v2 UI must never call a v2 Category an Account.
10. **UI scope change (2026-11-26).** The redesigned v2 UI ships with 2.0.0, not 2.1.0. Milestone E now builds a design system first (T4.10 to T4.12) from the approved design handoff in `docs/design/`, then the screens. The pure `InsightEngine` (T3.4) is added to milestone D so the Home and Analysis screens can lead with findings instead of charts. Task IDs were not renumbered, so existing `KI-*` references to T4.7 stay valid; table order is build order. The mascot stays out of 2.0.0 (section 9).
11. **Onboarding spans two acts.** Act 1 (local setup: T3.7, T3.8, T4.6, milestone E) and Act 2 (optional secure-and-sync: T6.7, milestone G) run through one step pipeline with persisted progress, so Act 2 plugs in without rewriting Act 1. Read section 5.1 to 5.3 before touching any UI task: they describe the look, how to read the design reference and the onboarding contract.

## 0. Rules of engagement (read first)

1. **One task at a time.** Do only the task you were given. Do not start the next one, and do not pre-build things later tasks will need.
2. **Allowed files are a hard fence.** Each task lists the paths it may create or edit. Everything else is read-only: v1 code, the router, themes, pubspec (unless the task says so) and generated files you did not generate.
3. **Do not rebuild, rename, move, reformat or tidy anything outside the task.** No refactors for taste, no folder moves, no style churn, no dependency upgrades, and no new abstractions the task does not name.
4. **Size cap: about 15 files changed and 600 net lines per task.** If you are heading past that, stop and propose a split.
5. **Rescope note, not rescope.** If a task cannot be finished inside its fence, stop and write a note: what blocks it, the smallest extra change that would unblock it, and what you could do without it. Then wait for the owner. Attach the matching `KI-*` ID from `docs/KNOWN_ISSUES.md` if the blocker is recorded there. A recorded issue is active only when the task is within that issue's listed scope. Preferences and 'it would be cleaner if' are not blockers.
6. **Ambiguity:** choose the simplest option, log it in one line in `docs/DECISIONS.md`, and continue. Ask only about blockers.
7. **Never invent data.** Redacted fixture statements supplied under `test/fixtures/` and `test/golden/` may be used only for parser tasks. A V1 database copy is required only at T2.4/T4.7 ([KI-002](KNOWN_ISSUES.md#ki-002-v1-data-preservation)); Supabase credentials are required only for account, sync, or server tasks ([KI-003](KNOWN_ISSUES.md#ki-003-supabase-project-setup)). Never commit real transactions or substitute invented data.
8. **Secrets.** Never commit credentials. Read them from build-time defines (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `RULES_BUNDLE_URL`, `RULES_PUBLIC_KEY`). The service-role key never appears in the app.
9. **Report at the end of each task:** files changed, tests added, gate results, decisions logged, open questions. Keep it short.

### Gates

- **Core gate (every task):** `dart analyze` and the tests of every package you touched are green. `dart analyze` is run in each touched package.
- **App gate (tasks that touch `lib/`):** In a clean Windows environment, `flutter analyze` and `flutter build windows --debug` succeed, and the existing v1 tests still pass. Until baseline debt is cleaned by an owner-approved task ([KI-005](KNOWN_ISSUES.md#ki-005-existing-analyzer-debt)), report the baseline analyzer issue delta instead of falsely claiming the analyzer is green.
- **UI gate (tasks under `lib/v2/features/**` and `lib/v2/design/**`):** every screen and component renders in light and dark themes, with a 1.3 text scale, at widths 360, 840 and 1280 without overflow; text tokens meet WCAG AA contrast; no `Color(` or `Colors.` literals outside `lib/v2/design/tokens/**`; every screen has empty, loading and error states with plain-language copy. Insight cards are tested with the longest template variant at 1.3 text scale. Every onboarding step can be completed with the keyboard alone.
- **Cutover (T4.7) onward:** the app gate covers everything, plus a launch smoke test.

### Why v1 keeps working during the build

New engines live in packages that v1 does not import. New UI lives in `lib/v2/` and is not reachable until the `USE_V2` flag is on. The v2 database is a separate file from the v1 database. So v1 compiles and runs throughout, and **you never edit v1 files to make v2 work**. Only T4.1 touches `lib/main.dart`, and only to add the flag. Only T4.8 deletes v1.

### Branches and commits

- `main` stays v1 and takes fixes only. `v2/integration` is the long-lived v2 line.
- Cut one branch per task from `v2/integration`. Name it `v2/<task-id>-<short-slug>` using the lowercase task id and hyphenated slug, for example `v2/t1-2-reconciler`.
- Merge with `--no-ff` only after all task gates pass, then delete the task branch.
- Never commit directly to `main` or `v2/integration`. Never force-push shared branches.
- Use Conventional Commits for every task commit:
  `"<type>(<scope>): <imperative summary> (T<x>.<n>)"`
- Allowed types are `feat`, `fix`, `docs`, `chore`, `test`, and `refactor`. Keep scopes small and package-specific, such as `core`, `data`, `crypto`, `v2`, `rules`, `docs`, or `deps`.
- End the subject with the task id in parentheses. Examples:
  `feat(core): add reconciler with full, partial and none levels (T1.2)`
  `test(core): cover Cr and Dr balance signatures (T1.2)`
  `docs(build): standardize task and milestone tags (T1.3)`
- Use `chore(integration): merge T<x>.<n> <short-task-name> (T<x>.<n>)` for the merge commit. Several small commits may be made on a task branch.
- Do not add task tags at intermediate task commits. Milestone tags are the only required release tags.

### Milestone tags

- Create one annotated tag after a milestone is merged and owner review has passed:
  `git tag -a v2.0.0-alpha.<N> -m "Milestone <letter> - <Milestone Name>"`
- Assign milestone numbers once, in build order: A=`1`, B=`2`, C=`3`, D=`4`, E=`5`, F=`6`, G=`7`, H=`8`, I=`9`, and increment consistently for later milestones.
- Tag the milestone tip on `v2/integration`, never on a task branch or a task merge commit.
- Push annotated tags explicitly with `git push origin v2.0.0-alpha.<N>`; do not use `git push --tags`.
- If a tag must be replaced before release, document the replacement in `docs/DECISIONS.md`; never move or force-update a published tag.

## 1. Product framing (FIXED)

Budget Audit answers: **where did my money go, and how does it compare with my budget?** Requirements: (1) create a budget, (2) evaluate expenditure against it, (3) show analysis that supports decisions.

1. End-to-end encryption is non-negotiable. The server never sees plaintext data, passwords or the DEK.
2. One vault per user, never shared. Partner features (exchange of encrypted aggregate reports) are out of scope for 2.0.0.
3. Authentication (Supabase) and decryption (the DEK) are separate. Logging in does not unlock the vault.
4. Offline-first. Everything except sync and rule updates works with no network.
5. Expenditure only. Money in is not stored. Money moved into savings is an outflow in a saving category.
6. Categories belong to the user. A budget is an immutable selection of (category, amount) lines.
7. Spend versus budget is derived at read time. Never store running totals.
8. UUID primary keys, integer minor-unit money, soft deletes.
9. Statement parsing is rule data interpreted by one engine, not one class per bank.
10. Removed, not hidden: Google Sheets, participants, roles, templates and group budgeting.
11. Findable: every destination is visible in navigation with an icon and a text label. Nothing is reachable only through a hidden menu.
12. Findings before charts: every analysis surface leads with a plain-language finding and, where one exists, an action. A chart is the evidence, never the headline.
13. Onboarding finishes the job: a user who completes it has categories and a first budget and, if they chose to secure their data, an account, a vault password, a confirmed recovery phrase and a vault ready to sync. A user who skips the secure act stays local-only and can finish it later from Settings.

## 2. Vocabulary (use these names in code and UI)

| Term | Meaning | V1 equivalent |
| --- | --- | --- |
| Vault | The user's encrypted data boundary, one per user | none |
| Category | A leaf the user tags spending with, e.g. Electricity, Venice trip | Account |
| Group | Optional user-defined label bundling categories, e.g. Household | Category |
| Budget | Immutable versioned list of category amounts for a period | Template |
| Budget line | One (category, amount) pair in a budget | Account.budgetAmount |
| Vendor | A normalised counterparty name | Vendor |
| Vendor default | The category a vendor usually maps to; a suggestion only | VendorMatchHistory, VendorPreference |
| Set aside | Outflow into an `is_saving` category, reported separately from Spent | none |
| Chunk | Unit of encrypted sync: one per month of transactions, plus one config chunk | none |
| Insight | A ranked, plain-language finding computed from reports (pace, biggest mover, unbudgeted, win), with a KES impact and an optional action | none |
| Pace | Spend so far divided by days elapsed, projected to the end of the period | none |

UI copy says Category, never Account. The words Vault, Ledger, Audit, Envelope, Batch and Diagnostics never appear in UI copy either; the encrypted space is "your data" or "your private backup". "Vault" stays an internal term for code and docs.

## 3. Repo layout and dependency rule

- `packages/ba_core`: pure Dart. No Flutter, no Drift, no PDF library. Money helpers, parser engine, reconciler, rules, report builder, merge, chunker.
- `packages/ba_data`: Drift v2 schema, DAOs, migrator. Depends on `ba_core`.
- `packages/ba_crypto`: crypto wrappers and key hierarchy. Depends on nothing else of ours.
- `lib/v2/`: adapters (the PDF library lives only here), services, view models and views for v2.
- `lib/v2/design/`: tokens, `ThemeExtension`, shared components and the debug gallery. Imports Flutter only; never services, DAOs or `ba_data`. Replaces v1's `ContentBox` and modal for v2; v2 code never imports the v1 versions.
- `lib/` (existing): v1. Untouched until T4.7 and T4.8.
- Dependencies point down only: `lib/v2` to `ba_data` to `ba_core`. `ba_core` never imports Flutter or Drift. Inside `lib/v2`: `features` to `design`, never the reverse.
- State management, navigation and widget conventions stay as in v1 (Provider, ChangeNotifier, go\_router, MVVM).

Approved new dependencies (anything else needs the owner's yes): `drift`, `sqlite3`, `uuid`, `cryptography` (and `cryptography_flutter`), `supabase_flutter`, `flutter_secure_storage`, a BIP-39 package, a QR package, plus the existing Syncfusion PDF package.

Fonts (Nunito for headings, Inter for body and figures) are bundled as assets. `google_fonts` is not approved: fetching fonts at runtime breaks offline-first. Progress tracks and category bars are plain widgets; the one trend chart reuses whatever charting package v1 already depends on (owner confirms in T4.12).

## 4. Local schema (Drift, SQLite) - used by T2.1

Every table has `updated_at` (UTC epoch ms). Money is `amount_minor INTEGER`. IDs are UUID v4 text.

```sql
groups(id pk, name, sort, color, archived_at, updated_at)
categories(id pk, group_id null, name, is_saving, color, archived_at, updated_at)
vendors(id pk, name, updated_at)
vendor_defaults(vendor_id pk, category_id, use_count, last_used, updated_at)
transactions(id pk, date, vendor_id, category_id, amount_minor, note,
             source_ref null, is_manual, deleted_at, updated_at)   -- outflows only
budgets(id pk, name, period, effective_from, supersedes_id null, archived_at, updated_at)
budget_lines(budget_id, category_id, amount_minor, pk(budget_id, category_id))
sync_state(chunk_id pk, base_version, dirty, last_synced)
meta(key pk, value)   -- schema_version, device_id, currency (default KES), later vault_id
```

- Unique partial index on `transactions(source_ref)` where not null: import deduplication.
- Budgets and lines are never updated after creation. Editing creates a new budget with `supersedes_id` and a new `effective_from`.
- The active budget for a date is the non-archived budget with the greatest `effective_from` on or before it. One active budget at a time.
- A vendor default is a suggestion. A per-transaction override updates the default.
- Spend in a category the active budget does not include is reported as unbudgeted.
- `is_saving` categories count as Set aside, never as Spent.
- A transaction's chunk is `tx:YYYY-MM` from its date; everything else lives in the `config` chunk.
- Store v2 data in a separate file named `budget_audit_v2.sqlite` in the same application-support data directory. The v1 database remains `budget_audit/db.sqlite`.
- `meta` keys that belong to one device (`local.device_id`, `local.setup_progress`, `local.setup_draft`) use the `local.` prefix and never enter any chunk or merge. Onboarding needs no schema change.

## 5. UI (built in milestone E, ships in 2.0.0)

Remove: participant management, local-password login, roles, template sharing, Google Sheets screens, group budgeting flows and the disabled "Generate with AI" card.

### Principles

1. **Visible navigation.** Six destinations, always on screen with icon and label: a navigation rail at 840dp and wider, a bottom bar below. No hamburger-only navigation.
2. **Findings before charts.** Screens lead with an insight or a number, then the evidence.
3. **Serious numbers, soft shell.** Money is large, plain and tabular (Inter). Personality lives in copy, empty states and motion, never in the figures.
4. **Never shame.** Copy says "Food is running warm", not "You overspent". Errors are plain language, never raw exceptions, never all-caps banners.
5. **No window chrome.** v1's `ContentBox` is replaced by `SectionCard` (static) and `DisclosureCard` (collapsible: whole header tappable, labelled chevron, no minimise, maximise or close glyphs). Disclosure is for optional detail only, such as a group's categories.
6. **Layout.** Content is centred with a 1200dp maximum width, two columns from 1000dp. The logo appears small in the navigation; large art is for onboarding and empty states.
7. **Vocabulary.** Spent, Set aside, Category, Group, Budget. Never Account, Template, Participant or Owner. Currency comes from `meta` (default KES), never a hard-coded `$`.

### 5.1 Visual language

This is the summary of the look agents are building toward. The approved screens in `docs/design/` are the contract.

- **Mood.** Relaxed, calm, warm and a little cute: a quiet notebook from a friendly stationery brand. Not a dashboard and not a presentation. Serious numbers, soft shell.
- **Themes.** Light "Paper" is the default and dark "Plum night" follows the OS setting; both are built and tested. Brand pink `#D1336F` marks primary actions and active navigation; soft pink `#FF8FB1` and sky `#7DD3FC` are fills. Surfaces are warm cream and white in light and plum-tinted (never neutral black) in dark.
- **Status is not brand.** On track `#0F9D75`, getting close `#D99A00`, over budget `#C2410C`. Pink and standard red are never used for status; `error` is for real errors only. `CategoryBar` alone owns the thresholds (under 80% on track, 80 to 100% close, over 100% over, fixed categories neutral). No screen colours a bar by hand.
- **Type.** Nunito for headings; Inter for body text and every number, with tabular figures. Money reads `KES 68,100`.
- **Restraint.** 48dp between sections and 16 to 24dp inside cards. At most one line of supporting text per element. No eyebrow labels, no subtitles under section titles, no icons beside section titles, no cards inside cards, no top bar, no avatar. The privacy line appears once, in the navigation rail, except where privacy is the subject (the secure act of onboarding).
- **Voice.** Warm, brief, first person ("I'll read it on your device"), never scolding. See section 2 for banned words.
- **Motion.** 200 ms ease-out on expanding sections and progress fills. Numbers may count up once. Nothing loops. Reduced motion is honoured. In 2.0.0 the mascot is the static logo inside a `MascotSlot`.
- **Layout.** Navigation rail (240dp, labelled) at 840dp and wider, bottom bar below, content centred at 1200dp maximum. Import is a focused single-column flow with a thin progress bar and keeps the rail. Onboarding hides the rail.

### 5.2 Reading the design reference

`docs/design/` holds, per screen: an approved PNG (`screens/`), the Stitch HTML export (`reference/`), and a spec card (`specs/`) with purpose, data contract, states, copy keys and a "do not build" list.

1. The PNG is the visual contract. The HTML is only for measuring spacing, sizes and structure and for token names.
2. Never paste or port the HTML or Tailwind classes. Build with tokens and the shared components. A value that matches no token is rounded to the nearest token.
3. The spec card and the copy deck win over the PNG's or HTML's text. The reference contains placeholder copy and some invented elements.
4. Scripts in the reference show behaviour only. Remote fonts and the Tailwind CDN are ignored; the app uses bundled fonts.
5. Build only what the data contract can produce. If a screen seems to need more, file a rescope note.

Known invented elements in the reviewed references (the spec cards supersede this table):

| Screen | Do not build |
| --- | --- |
| Home | "Audit Note #882", "Vault Open", the avatar and top bar, "safe burn", "Good buffer", "Target met", "Allocations committed", the mascot strip (2.1.0), sparklines, ride pills and streak ribbons, repeated privacy lines, "Post-audit clean". Say "91% used", not "91% pace". |
| Import review | "Batch #084", the capitalised "FULL MATCH" stamp, "Zero Network Callbacks", "Offline Parser v2", category suggestion chips that vendor defaults and bundled hints cannot supply, invented payment details |
| Add a statement | The four-stage stepper (use a three-step bar), the "State Preview" labels, the help footer and its USSD code, the bank-format badges |
| First run | The watermark, the dropzone preview, the three step cards, the trust pill, the list of banks (only supported institutions may ever be named) |
| Analysis | "Reallocate", "Audit micro-spends", "Small and often", the slack insight, eyebrow labels, section icons, "Vault: Active & Synced", "View all 19 merchants", invented spend breakdown chips |

### Destinations

- **Home** (this period at a glance): period title with previous and next only, Spent against budget, Set aside, left to spend and days left, up to three insights, top five categories as bars, unbudgeted callout, an Add statement button. No filters. First run leads with Add your first statement. Every card deep-links to Analysis with a preset.
- **Import** (stepper): drop a statement (bank auto-detected, manual override available; password asked only when the PDF is encrypted), review (counts and reconciliation level in plain words), assign categories per vendor with vendor-default suggestions (one decision resolves every row for that vendor), confirm.
- **Budget**: the active budget, history of past budgets (read-only), create a new version, copy previous, starting shapes: blank, copy last, 50/30/20 at group level.
- **Categories**: create, rename, archive, group, saving flag, manual saving entry.
- **Analysis** (across periods): one scrolling page, no nested tabs: Insights (full list), Where it went (groups opening into categories), Trend (cumulative spend against a straight budget-pace line with a dashed projection, plus monthly totals), Vendors (top by amount and by frequency).
- **Settings**: currency, vendor defaults (view, edit, remove), archived budgets and categories, about. Security, Devices and Export sections are added by T6.5, T8.1 and T8.3. While the secure act of onboarding is incomplete, one "Finish securing your data" row resumes it (T6.7).

### Home versus Analysis

They are split by time horizon, not by data. Both read the same `Report` and the same `InsightEngine` output and share components with a compact flag, so no logic is duplicated. Home answers "how am I doing this period?". Analysis answers "what patterns do I have across periods?".

### Insights in 2.0.0

Insights are structured facts computed in `ba_core` (T3.4) and turned into sentences by the `InsightFormatter` (T3.5). No model is involved.

- **Kinds:** pace, biggest mover, unbudgeted, win.
- **Selection:** candidates below the minimum KES and percentage are dropped. Fixed spend (monthly totals within 5 percent of their mean over the last three periods) is never flagged. Fewer than two complete periods of history means no comparison insights and a friendly "comparisons arrive after one more month" note. Thresholds are named constants, logged in `docs/DECISIONS.md`.
- **Roll-up:** when several categories qualify for the same kind, the largest leads and the rest become "+N more" inside the same card; Analysis lists them all. One card per category.
- **Home slots:** at most three cards, filled from three slots (needs attention: pace, unbudgeted; movement: mover; good news: win), backfilled by the next best candidate with at most one card per kind. Ranking is KES impact, then recency, then name, so output is deterministic.
- **Wording:** three to four template variants per kind and shape (one subject, two, three or more), chosen by a stable hash of period, kind and subject, so wording stays put within a period and changes in the next. Templates live in `assets/copy/insights.en.json`. A test lints the pack for shaming words and banned vocabulary.
- **Actions:** every insight carries a typed target (transactions of a category, payments to a vendor, the trend, the unbudgeted list) that the router resolves to the filtered transactions list (T4.14) or an Analysis section.

### 5.3 Onboarding

Two acts run through one step pipeline. Act 1 (local) is required and works offline. Act 2 (secure and sync) is optional and starts from a "set up now or maybe later" gate. Progress is numbered per act; the gate and the done screen are unnumbered. Three entry paths exist: a new user, a user migrated from v1 (T4.7; sees a welcome-back summary and skips Act 1), and a returning user on a new device (link to the restore flow in T7.5, hidden until it exists).

| Step id | Act | Required | The user | Commit point and side effects |
| --- | --- | --- | --- | --- |
| `welcome` | local | yes | Starts, or sees the welcome-back summary | None |
| `spend` | local | yes | Picks starter categories, renames, adds their own, marks saving categories | Draft only |
| `budget` | local | yes | Chooses a shape (blank, or split a monthly total 50/30/20 by group), sets amounts (at least one above zero) | `SetupService.applyLocal`: one transaction creates groups, categories, the first budget and its lines, sets `meta.currency` and `local.device_id`, clears the draft, marks local setup done |
| `statement` | local | no | Optionally adds a first statement through the embedded Import (T4.4) and sees a small "where it went" result | Import commits through `ImportService` |
| `gate` | secure | no | Sets up a private backup or says "maybe later" | Persists the choice |
| `email_code` | secure | if chosen | Enters an email and the one-time code | Session via `AuthGateway` |
| `vault_password` | secure | if chosen | Creates the vault password (at least 10 characters, calm strength hint) | Memory only |
| `recovery_phrase` | secure | if chosen | Reveals and writes down 12 words, then re-enters three requested words | Memory only |
| `lock_up` | secure | if chosen | Waits: generate the DEK, wrap it with the password and the phrase, upload the wrapped keys, adopt local data (T6.6), store `vault_id` | Atomic: nothing is uploaded unless every wrap succeeded |
| `done` | both | yes | Sees a summary and goes Home | Marks setup complete |

Rules:

1. A step never touches Supabase or crypto directly. It calls `SetupService`, `AuthGateway` or the key services, and the view never sees a secret except the phrase it displays.
2. Persisted progress (`local.setup_progress`) holds only step ids, the gate choice and non-secret drafts (selected categories, amounts, the email). It never holds a password, DEK or phrase.
3. A kill at any step resumes at that step with entered values intact. A kill during the secure act discards its secrets; the phrase and DEK are regenerated on resume.
4. The DEK is generated in `lock_up` only, so an interruption before it leaves nothing behind. Wrapped keys reach the server only after the phrase is confirmed.
5. Offline during the secure act defers it with a plain-language message and leaves the app fully usable. Skipping leaves a valid local-only state that Settings can resume.
6. Argon2id has no progress callback: show an indeterminate calm state, and after 10 seconds a "this device is a little slow, still working" line.
7. Every step has back, skip where allowed, and typed errors the view maps to copy. The copy deck is `assets/copy/onboarding.en.json`, derived from `docs/design/`.

```dart
enum SetupAct { local, secure }
enum MascotMood { happy, thinking, worried, sleepy, working, proud } // 2.0.0 renders the static logo for all
enum SetupError { invalidEmail, offline, rateLimited, wrongCode, weakPassword,
                  passwordMismatch, phraseMismatch, lockUpFailed, importFailed }

class SetupViewState {
  final String stepId;
  final SetupAct act;
  final int stepNumber, stepCount;   // per act; null-like (0) for gate and done
  final bool canGoBack, canSkip, canContinue;
  final SetupBusy busy;              // idle | indeterminate | determinate(fraction)
  final List<SetupError> errors;
  final MascotMood mood;
  final String copyKey;              // headline, body and reaction lines resolve from the copy deck
}

abstract class SetupStep {
  String get id;
  SetupAct get act;
  bool get required;
  Future<StepResult> submit(SetupDraft draft); // validates, runs this step's side effects, returns the next step or errors
}
```

## 6. Task plan

Each row is one task, one branch, one merge. Allowed files are the fence from section 0. Milestones end with an owner review and an alpha tag.

### Milestone A - Safety net (no behaviour change)

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T0.1 | Record golden outputs of the existing M-PESA, Equity, CSV and OFX parsers from the supplied redacted fixtures ([KI-001](KNOWN_ISSUES.md#ki-001-m-pesa-paid-in-column)) | `test/golden/**`, `test/fixtures/**` | One golden JSON per fixture; a test re-runs the old parser and matches it; no `lib/` change; no real or invented transactions |
| T0.2 | Create empty packages `ba_core`, `ba_data`, `ba_crypto` and path dependencies | `packages/**`, `pubspec.yaml`, `analysis_options.yaml`, `pubspec.lock` | Each package has its own pubspec with a compatible SDK constraint and placeholder test; root path dependencies resolve; `flutter pub get` and the app build succeed |

### Milestone B - Parser engine (core stays pure)

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T1.1 | `ParsedRow` contract, minor-unit money parsing, date parsing helpers | `packages/ba_core/lib/models/**`, `packages/ba_core/lib/money/**`, `packages/ba_core/test/**` | Tests for thousands and decimal formats, rounding, negatives |
| T1.2 | Reconciler with `full`, `partial`, `none` levels | `packages/ba_core/lib/reconcile/**`, tests | An altered balance fails; Cr/Dr balances handled; OFX-style ending-balance check passes |
| T1.3 | Rule model, JSON loader, validator | `packages/ba_core/lib/rules/**`, tests | Invalid rules rejected with a clear message; sample rules load |
| T1.4 | `header_table` interpreter over a list of positioned words (pure) | `packages/ba_core/lib/engine/**`, tests | Hand-built word lists cover wrapped details, an empty cell, reordered columns |
| T1.5 | Syncfusion adapter: PDF to positioned words | `lib/v2/adapters/**`, its test | Returns words with bounds for a fixture; the verified API is noted in `DECISIONS.md` |
| T1.6 | `mpesa.json` rule and parity with its golden ([KI-001](KNOWN_ISSUES.md#ki-001-m-pesa-paid-in-column)) | `assets/rules/mpesa.json`, parity test | Output equals the golden except differences listed in `DECISIONS.md`; Paid In capture becomes in scope |
| T1.7 | `equity.json` rule and parity | `assets/rules/equity.json`, parity test | Same as T1.6 |
| T1.8 | CSV extractor and one CSV rule | `packages/ba_core/lib/extract/csv/**`, rule, tests | Parity with the CSV golden |
| T1.9 | Tolerant OFX extractor (tag scanner, not an XML parser) and rule | `packages/ba_core/lib/extract/ofx/**`, rule, tests | Handles SGML-style v1 files with unclosed tags and date suffixes such as `[3:EAT]`; `FITID` becomes `source_ref` |

### Milestone C - Data layer (no UI)

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T2.1 | Drift v2 schema | `packages/ba_data/lib/schema/**`, tests | In-memory tests for the unique `source_ref` index and foreign keys |
| T2.2 | DAOs: groups, categories, vendors, vendor defaults | `packages/ba_data/lib/dao/**`, tests | CRUD plus archive; default upsert increments `use_count` |
| T2.3 | DAOs: transactions (dedupe) and immutable budgets with lines | `packages/ba_data/lib/dao/**`, tests | Duplicate `source_ref` is ignored; budgets cannot be mutated through the API |
| T2.4 | V1 migrator reading the v1 file with raw read-only SQL ([KI-002](KNOWN_ISSUES.md#ki-002-v1-data-preservation)) | `packages/ba_data/lib/migrator/**`, `test/fixtures/v1/**`, `packages/ba_data/test/**` | Fixture migrates with matching counts and totals; idempotent; the input path `budget_audit/db.sqlite` is opened in read-only mode and is never modified |

### Milestone D - Domain logic (no UI)

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T3.1 | `BudgetResolver` and pure `ReportBuilder` | `packages/ba_core/lib/report/**`, tests | Tests: unbudgeted spend, set aside, budget version change mid-history, archived categories |
| T3.2 | `ImportService`: adapter, engine, reconcile, dedupe, vendor suggestions | `lib/v2/services/import_service.dart`, tests | Importing a fixture twice adds zero rows |
| T3.3 | Walking skeleton: a command that imports a fixture into a temp v2 database and prints a report | `tool/ba_dev.dart` | Runs end to end from the command line |
| T3.4 | `InsightEngine`: candidates for pace, biggest mover (attributed to its top vendors), unbudgeted and win; thresholds; thin-data guard; fixed-spend exclusion; roll-up by kind ("+N more"); one card per category; three Home slots with backfill; deterministic ranking (KES impact, then recency, then name). Returns structured `Insight` (kind, subjectId, impactMinor, facts, typed `InsightTarget`, extraCount), never text (pure) | `packages/ba_core/lib/insights/**`, tests, `tool/ba_dev.dart` (print insights only) | Deterministic output for hand-built reports; two cards of the same kind roll up; fixed spend is never flagged; fewer than two complete periods yields no comparison insights; thresholds are named constants |
| T3.5 | `InsightFormatter` and template pack: turns an `Insight` into `FormattedInsight` (headline, supporting line, action label, target). Three to four variants per kind and shape, picked by a stable hash of period, kind and subject. The parsed JSON pack is injected; asset loading lives in `lib/v2` | `packages/ba_core/lib/insights/format/**`, `assets/copy/insights.en.json`, tests | Every placeholder is filled from facts; every variant fits the length cap; golden sentences for fixed inputs; wording is stable within a period and varies across periods; a lint test rejects shaming words and banned vocabulary |
| T3.6 | Read models for drill-down and trend: transactions by category, vendor and period; daily cumulative series; monthly totals (skip anything T3.1 already exposes) | `packages/ba_core/lib/report/**`, `packages/ba_data/lib/dao/**`, tests | A filtered list and both series come from fixtures; archived categories and soft-deleted rows are handled |
| T3.7 | Setup model (pure): `SetupProgress` and the step pipeline (ids, order, skip and resume rules), `StarterPack` model, loader and validator (`assets/seed/starter_pack.json`: groups, categories with `is_saving`, swatch colours, shares for the budget shapes) | `packages/ba_core/lib/setup/**`, `assets/seed/starter_pack.json`, tests | Resume from every persisted state; skipping the secure act leaves a valid local-only state; starter names are unique and colours valid; budget shapes sum to the entered total |
| T3.8 | `SetupService` (local act): applies starter categories and the first budget in one transaction, sets currency and `local.device_id`, persists and loads `local.setup_progress` and `local.setup_draft`, exposes `markLocalDone(migrated)` | `lib/v2/services/setup/**`, tests | Idempotent; a kill mid-way leaves no partial data; running twice adds no rows; progress keys carry the `local.` prefix |

### Milestone E - Design system, UI and cutover (UI ships in 2.0.0)

Design source of truth: `docs/design/` (approved Stitch export: PNG, reference HTML, spec card per screen). Read sections 5.1 to 5.3 first. Stitch output is reference material, never code to paste: no generated HTML or CSS enters the repo outside `docs/design/`. Screens are built only inside `lib/v2/features/**` using the existing MVVM conventions, and only from components in `lib/v2/design/**`. Table order is build order; IDs were not renumbered, so `KI-*` references stay valid.

**E-1 Design system (build first)**

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T4.1 | `USE_V2` flag, v2 router and responsive shell with the six destinations, a `/transactions?category=&vendor=&period=` route and placeholder pages | `lib/main.dart` (flag line only), `lib/v2/app/**` | Default build is unchanged; the flag build shows the shell; rail at 840dp and wider, bottom bar below; every destination has icon and label; onboarding can hide the rail |
| T4.10 | Design intake: commit the approved Stitch export per screen (PNG, reference HTML, spec card), the token table, the copy decks (insights, onboarding) and `docs/design/README.md` mapping each screen to its task | `docs/design/**`, `docs/DECISIONS.md` | Every screen in section 5 and every onboarding step has all three artifacts; the token table reconciles Stitch's generated palette with the status tokens (on track, close, over); owner approval is logged; no generated code outside `docs/design/` |
| T4.11 | Tokens and `ThemeExtension`: light and dark colours, status colours, type scale, radii, spacing, motion, bundled fonts | `lib/v2/design/tokens/**`, `assets/fonts/**`, `pubspec.yaml` (font declarations only), `lib/v2/app/**` (theme wiring only), tests | Both themes build; a test checks AA contrast for text tokens; no colour literals outside tokens; v1 theme untouched |
| T4.12 | Data components: `SectionCard`, `DisclosureCard`, `StatTile`, `CategoryBar` (owns status thresholds), `InsightCard` (renders `FormattedInsight`) | `lib/v2/design/components/**`, tests | A widget test per component in both themes; UI gate sizes pass; `CategoryBar` never exceeds its track and shows an over marker; the charting package choice is logged |
| T4.13 | Flow components: `EmptyState`, `ResponsiveModal`, `MascotSlot` (static logo, takes a `MascotMood`), `StepScaffold` (progress, title, body, actions), plus a debug-only gallery | `lib/v2/design/components/**`, `lib/v2/design/gallery/**`, tests | A widget test per component in both themes; UI gate sizes pass; the modal takes its colours from tokens; the gallery shows every component and state |

**E-2 Screens (each has empty, loading and error states)**

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T4.2 | Categories and groups screen, manual saving entry | `lib/v2/features/categories/**` | Create, rename, archive, set group and saving flag |
| T4.3 | Budget screen | `lib/v2/features/budget/**` | New version, copy previous, three starting shapes; past budgets listed read-only |
| T4.4 | Import screen as a stepper | `lib/v2/features/import/**` | Drop, review, assign by vendor, confirm; bank auto-detected with manual override; password asked only for an encrypted PDF; no institution chips and no owner field; reconciliation level shown in plain words; can be hosted inside onboarding (no rail) and returns the number of transactions saved |
| T4.14 | Filtered transactions list (the target of insight links) | `lib/v2/features/transactions/**` | Filter by category, vendor and period; newest first; recategorise a transaction (the vendor default updates); route parameters match T4.1 |
| T4.5 | Home screen driven by `Report` and `InsightEngine` | `lib/v2/features/home/**` | Matches sections 5 and 5.1; renders `FormattedInsight`; navigates by each insight's target; first run leads with Add your first statement; no filters |
| T4.15 | Analysis screen | `lib/v2/features/analysis/**` | Insights, Where it went, Trend and Vendors on one scrolling page; projection line drawn; no nested tabs; vendors limited to a top list |
| T4.16 | Settings screen | `lib/v2/features/settings/**` | Currency; vendor defaults viewable, editable and removable; archived budgets and categories listed |
| T4.6 | Onboarding, Act 1 (local): `OnboardingViewModel` per section 5.3, step pipeline host, steps `welcome`, `spend`, `budget`, `statement` and `done`, welcome-back path for migrated users, copy deck `assets/copy/onboarding.en.json`, step registry ready for T6.7 | `lib/v2/features/onboarding/**`, `assets/copy/onboarding.en.json` | A new user reaches Home with categories and a budget; a kill at any step resumes there with entered values intact; every step has back, skip where allowed, and typed error states; the secure act is registered but hidden by a flag until T6.7 |

**E-3 Cutover**

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T4.7 | **Cutover.** Needs owner approval after the owner has validated the migrator on a copy of real v1 data ([KI-002](KNOWN_ISSUES.md#ki-002-v1-data-preservation)). Copy `budget_audit/db.sqlite` as a backup before migration, migrate at first launch, flip the default | `lib/main.dart`, `lib/v2/app/**`, `lib/v2/services/setup/**` | v1 users open v2 with their data; the timestamped backup exists beside the v2 data; migration is idempotent and never opens v1 for write; migrated users skip Act 1 and see the welcome-back summary (`markLocalDone(migrated)`) |
| T4.8 | Delete v1 Dart code and the flag, in its own easily reverted merge | `lib/**` (deletions only) | Everything green; no import of removed v1 code |
| T4.9 | Remove obsolete v1 dependencies, assets and platform integrations | `pubspec.yaml`, `pubspec.lock`, `assets/**`, `android/**`, `ios/**`, `linux/**`, `macos/**`, `windows/**` | Remove Google Sheets/group/participant-only dependencies and assets only when no v2 code imports them; app builds on owner-approved platforms |

Owner review for milestone E includes a first-run test: three first-time users each complete onboarding, import a statement and say where most of the money went, without help.

### Milestone F - Remote rule updates

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T5.1 | Signed bundle format and verification (verifier injected), version and `engine_min` checks | `packages/ba_core/lib/rules/bundle/**`, tests | Tampered and downgraded bundles are rejected |
| T5.2 | Layered `RulesSource`: bundled asset, cache directory, remote URL | `lib/v2/rules/**`, tests | Offline first run works from the asset |
| T5.3 | Fallback ladder in `ImportService`, opt-in failure-report queue, plain-language UI | `lib/v2/services/**`, `lib/v2/features/import/**` | A changed header fails on old rules and succeeds after a newer bundle loads |
| T5.4 | Bundle signing script and fixture check | `tool/rules/**` | Script signs a bundle and runs every rule on fixtures |

### Milestone G - Account and keys ([KI-003](KNOWN_ISSUES.md#ki-003-supabase-project-setup); needs Supabase credentials from the owner)

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T6.1 | Server migration and policy tests (the owner applies it) | `supabase/migrations/**`, `supabase/tests/**` | SQL from section 7.3; a second test user cannot read the first user's rows |
| T6.2 | Supabase config, `AuthGateway` (email one-time code sign-in is the default; no sign-in secret is ever used to derive a key), sign up, in and out | `lib/v2/remote/**`, `lib/v2/features/account/**` | Session persists across restarts; the account credential is never used for key derivation |
| T6.3 | Crypto primitives with known-answer tests | `packages/ba_crypto/**` | AES-GCM, Argon2id, X25519, HKDF, Ed25519 verified against test vectors |
| T6.4 | Key hierarchy: DEK, password wrap, recovery wrap, 12-word phrase | `packages/ba_crypto/lib/hierarchy/**`, tests | Round trips; wrong password fails; wrapped blobs hold no plaintext |
| T6.5 | Security components and flows: vault password creation and strength hint, recovery-phrase show and confirm, unlock, recovery, change password (reusable steps and screens; T6.7 hosts the setup ones) | `lib/v2/features/security/**` | Forget password then recover with the phrase, data untouched; a phrase is confirmed only by re-entering the requested words |
| T6.6 | Adopt local data into the vault (store `vault_id`, no upload) | `lib/v2/features/account/**`, `lib/v2/services/**` | Local-only use still works when signed out |
| T6.7 | Onboarding, Act 2 (secure and sync): `gate`, `email_code`, `vault_password`, `recovery_phrase`, `lock_up` and the secure side of `done`, hosted by the T4.6 pipeline; resume from Settings through "Finish securing your data" | `lib/v2/features/onboarding/steps/secure/**`, `lib/v2/services/setup/**`, `lib/v2/features/settings/**` (the resume row only), tests | A new user finishes onboarding with an account, a vault password and a confirmed phrase in one pass; a kill at any step resumes; wrapped keys are uploaded only after the phrase is confirmed; offline defers the act and leaves the app usable; skipping leaves a valid local-only state |

### Milestone H - Encrypted sync

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T7.1 | Chunker and chunk encryption (pure) | `packages/ba_core/lib/sync/chunker/**`, tests | Round trip; tampered ciphertext fails clearly |
| T7.2 | Record-level `MergeEngine` | `packages/ba_core/lib/sync/merge/**`, tests | Two clients converge identically in either order |
| T7.3 | `ChunkTransport` interface and Supabase Storage implementation | `packages/ba_core/lib/sync/transport.dart`, `lib/v2/remote/**` | Upload, confirm and download work against a test project |
| T7.4 | `SyncService` (dirty tracking, push, pull, conflict loop) and status UI | `lib/v2/services/sync/**`, `lib/v2/features/sync/**` | Conflict loop terminates; status and last-synced shown |
| T7.5 | Restore on a clean install | `lib/v2/features/restore/**` | Delete the local database, sign in, unlock, totals match |

### Milestone I - Devices and release

| ID | Task | Allowed files | Done when |
| --- | --- | --- | --- |
| T8.1 | Device keypair and QR pairing, with copy-paste fallback for desktops | `lib/v2/features/devices/**`, `packages/ba_crypto/lib/device/**` | Second device gets the DEK without the server seeing it |
| T8.2 | Device list, revoke, DEK rotation | same | Revoked device cannot fetch new data; rotation completes |
| T8.3 | Account deletion, data export and import | `lib/v2/features/settings/**` | Deletion removes server rows and local keys |
| T8.4 | Hardening checklist and recovery drill | `docs/**` | Checklist signed off by the owner |

## 7. Specs the tasks refer to

### 7.1 Parser contract and rule format (T1.x)

- Output: `ParsedRow(ref, date, vendorRaw, amountMinor, direction, balanceMinor?)`. The engine parses inflows too, to reconcile, then drops them before returning.
- The pipeline has three stages: an **extractor** turns a file into raw records (`pdf_words`, `csv`, `ofx`), the **interpreter** applies the rule, and the **reconciler** verifies.
- For PDFs, find the header row by label, derive each column's x-range, assign words to columns, and start a new row when the designated column matches a pattern. Other lines are continuations appended to the previous row's details. Regex only validates a single cell or cleans a vendor string.
- A rule is JSON with `institution`, `rule_version`, `engine_min`, `extractor`, `detect`, `layout`, `direction`, `fields`, `keep_rows`, `skip_rows_containing` and an ordered `vendor` list where the first matching step wins. Direction modes: `columns`, `signed`, `drcr_column`, `balance_delta` (fallback only). No loops or nested conditionals in the format. If a bank seems to need them, file a rescope note.
- Reconciliation levels: `full` (every row against the running balance), `partial` (opening plus rows equals the ending balance, as in OFX), `none` (the user confirms from the preview).
- Capture the receipt number or `FITID` as `source_ref`. Money is never a double.

### 7.2 V1 migrator mapping (T2.4)

Read the v1 file read-only with raw SQL. Write only to the v2 file.

- v1 Categories become Groups. v1 Accounts become Categories, de-duplicated by case-insensitive (group, name).
- Each Template becomes a Budget (`effective_from` is its creation date), chained with `supersedes_id`. Each account's `budgetAmount` becomes a budget line.
- Transactions: amount times 100, rounded; account mapped to category; `is_manual` false; `source_ref` null.
- VendorMatchHistories collapse into `vendor_defaults`, taking the category with the highest `use_count` per vendor. VendorPreferences has no category mapping in v1 and is dropped.
- Dropped: Participants, TemplateParticipants, SyncLog, ChartSnapshots, ParticipantIncomes (export the last to a JSON file beside the backup first). Collapse other participants' transactions into the one local owner and record the count.

### 7.3 Server schema (T6.1)

```sql
create table public.vaults (
  vault_id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id) on delete cascade,
  created_at timestamptz not null default now());
create table public.wrapped_keys (
  vault_id uuid not null references public.vaults(vault_id) on delete cascade,
  wrap_method text not null,   -- 'password', 'recovery_phrase', 'device:<uuid>'
  wrapped_dek text not null,
  kdf_params jsonb,
  updated_at timestamptz not null default now(),
  primary key (vault_id, wrap_method));
create table public.devices (
  device_id uuid primary key,
  vault_id uuid not null references public.vaults(vault_id) on delete cascade,
  name text, public_key text not null,
  created_at timestamptz not null default now(), revoked_at timestamptz);
create table public.sync_metadata (
  vault_id uuid not null references public.vaults(vault_id) on delete cascade,
  chunk_id text not null, version bigint not null, object_key text not null,
  last_modified_by_device text,
  last_updated timestamptz not null default now(),
  primary key (vault_id, chunk_id));

create or replace function public.confirm_chunk(
  p_vault_id uuid, p_chunk_id text, p_base_version bigint,
  p_object_key text, p_device text)
returns bigint language plpgsql security invoker set search_path = ''
as $$
declare new_v bigint;
begin
  if p_base_version = 0 then
    insert into public.sync_metadata (vault_id, chunk_id, version, object_key, last_modified_by_device)
    values (p_vault_id, p_chunk_id, 1, p_object_key, p_device)
    on conflict do nothing returning version into new_v;
  else
    update public.sync_metadata
       set version = version + 1, object_key = p_object_key,
           last_modified_by_device = p_device, last_updated = now()
     where vault_id = p_vault_id and chunk_id = p_chunk_id and version = p_base_version
    returning version into new_v;
  end if;
  if new_v is null then raise exception 'version_conflict'; end if;
  return new_v;
end $$;
```

- Enable RLS on all four tables. One policy pattern each, for both `using` and `with check`: the row's vault belongs to a vault whose `owner_id = (select auth.uid())`. The signup trigger inserts `owner_id` only, with `set search_path = ''` and schema-qualified names. Keep the diagnostic `test` table out of production.
- Create a private bucket `vault-chunks`. A policy on `storage.objects` allows authenticated users only objects whose first folder is a vault they own (`(storage.foldername(name))[1]` matched against `vaults.vault_id::text` and `owner_id`).

### 7.4 Keys and crypto rules (T6.x, T8.x)

- Use audited packages. Never hand-roll primitives.
- A random 256-bit DEK encrypts data. It is wrapped by a password-derived key and by a recovery-phrase-derived key (Argon2id, parameters stored in `kdf_params`, tuned on the slowest target device and recorded in `DECISIONS.md`).
- AES-256-GCM with a fresh random 96-bit nonce for every encryption. Chunk id and schema version are associated data.
- Show the 12-word recovery phrase once at setup, require the user to re-enter selected words, and never store it.
- Changing the password re-wraps the same DEK. Data is never re-encrypted for that.
- Device wrapping: ephemeral X25519 plus HKDF plus AES-GCM. Be honest in the UI that revoking a device cannot erase a DEK it already held; real revocation is DEK rotation.
- Never log keys, phrases, tokens or transaction text.
- The account sign-in secret and the vault password must never be the same secret. Supabase Auth receives its credential, so a key derived from it would let the server unwrap the DEK. Default: sign in with an email one-time code and keep one separate vault password. Fallback: two passwords with explicit copy. Verify one-time-code support in the chosen `supabase_flutter` version and log the decision.
- Secrets (vault password, phrase, DEK) live only in memory during onboarding and are zeroed after `lock_up`. Persisted setup state never contains them.

### 7.5 Sync rules (T7.x)

```dart
abstract class ChunkTransport {
  Future<Manifest> fetchManifest(String vaultId);
  Future<Uint8List> download(String vaultId, String chunkId);
  /// Uploads to a random object key, then commits atomically.
  /// Throws VersionConflict if baseVersion is stale. Returns the new version.
  Future<int> uploadAndCommit(String vaultId, String chunkId, int baseVersion,
      Uint8List ciphertext, String deviceId);
}
```

- Upload to `{vault_id}/{chunk_id}/{random-uuid}`, then call `confirm_chunk`. On `version_conflict`, delete the orphan, pull, merge, retry. Delete the superseded object after a successful confirm.
- Merge rule, one for every table: union by `id`; the later `updated_at` wins; `deleted_at` counts as an edit. Ordinary conflicts never prompt the user.
- Chunks: `tx:YYYY-MM` per month plus one `config` chunk. Editing a record marks only its chunk dirty.

## 8. Infrastructure decisions

1. **No custom server.** The app talks to Supabase directly: Auth, RLS, Storage and the `confirm_chunk` function. Moving chunk storage to R2 later means writing a second `ChunkTransport`, with no change to chunking, encryption or merge.
2. **Rules hosting:** any static host. Signed bundles make the host untrusted.
3. **Failure-report endpoint:** undecided. Keep the local queue until the owner chooses.
4. **Free-plan caution:** Supabase free projects pause after a week of inactivity. Use a paid plan once real users depend on sync.
5. **Email delivery:** sign-in codes need reliable email. Supabase's built-in sender is heavily rate-limited and not meant for production, so configure a custom SMTP provider before testing T6.2 with real users. Verify the current limits.

## 9. Out of scope for 2.0.0

Partner or household reports, shared vaults, income tracking, savings goals, LLM categorisation, OCR of scanned statements, multi-currency, and tap-to-map-columns. Also out of scope for 2.0.0 and planned for 2.1.0: the mascot (the design reserves its slot with the static logo), insight kinds beyond pace, biggest mover, unbudgeted and win (small leaks, slack), insight dismiss and snooze, user-editable fixed-versus-flexible flags, a quiet-mode setting, an on-device language model for insight wording, and embedding-based vendor categorisation (a 2.1.0 spike, desktop only). The `Report` object, `is_saving` categories, `vendor_defaults` and the rule format are the seams for these, so none should need a schema change. Do not start any of them.
