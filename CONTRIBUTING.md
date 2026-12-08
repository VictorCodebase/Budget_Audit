# Contributing

Start with [`README.md`](README.md) for setup and
[`ARCHITECTURE.md`](ARCHITECTURE.md) to find the code you need. For v2 work,
the detailed task plan and product constraints are in the
[build handout](docs/Budget%20Audit%20v2.0.0%20-%20Build%20Handout.md).

## Work in a task fence

- Do one assigned task at a time. Its allowed paths are a hard edit fence;
  everything else stays read-only.
- Keep a task to about 15 changed files and 600 net lines. If it needs more,
  stop and propose a split.
- If the task cannot fit its fence, write a rescope note: blocker, smallest
  additional change needed, and what can proceed without it. Include a relevant
  `KI-*` from `docs/KNOWN_ISSUES.md` when applicable, then wait for approval.
- Do not add real financial data or credentials. Use only approved redacted
  fixtures for parser work.

## Branches and commits

For numbered v2 build-plan tasks:

1. Start from `v2/integration`; make one task branch per task:
   `v2/<task-id>-<short-slug>` (for example, `v2/t1-2-reconciler`).
2. Never commit directly to `main` or `v2/integration`, and never force-push a
   shared branch. `main` is reserved for v1 fixes.
3. Use Conventional Commits for each task commit:
   `<type>(<scope>): <imperative summary> (T<x>.<n>)`

Allowed types are `feat`, `fix`, `docs`, `chore`, `test` and `refactor`.
Prefer a small scope such as `core`, `data`, `crypto`, `v2`, `rules` or `docs`.

```text
feat(core): add transaction reconciler (T1.2)
test(data): cover v1 migration mapping (T2.4)
docs(docs): explain the v2 import flow (T1.3)
```

## Gates

Run the relevant checks for the task; note any platform limitation rather than
claiming a gate passed.

| Scope | Required checks |
| --- | --- |
| Every changed Dart package | `dart analyze` and that package's tests |
| Changes under `lib/` | App tests and the app gate: `flutter analyze` and `flutter build windows --debug` on Windows |
| `lib/v2/features/**` or `lib/v2/design/**` | Also check light/dark themes, 1.3 text scale, widths 360/840/1280, overflow, WCAG AA text contrast, empty/loading/error states and keyboard-only onboarding |
| T4.7 cutover and later | App gate plus a launch smoke test |

The analyzer has existing baseline findings (see
[`KI-005`](docs/KNOWN_ISSUES.md#ki-005-existing-analyzer-debt)). Until an
approved cleanup task changes that baseline, report the findings delta in
touched files; do not report the analyzer as clean. Windows validation cannot
be replaced by a Linux build.

## Pull requests

1. Open one focused PR per task, targeting `v2/integration` for v2 work or
   `main` for an explicitly assigned v1 fix.
2. Describe the change and its scope. Include tests added, exact gate results,
   decisions logged, platform limitations and open questions.
3. Keep the task fence intact. If review or implementation reveals out-of-scope
   work, propose a rescope instead of silently expanding the PR.
4. Merge only after the task gates pass and review is complete. Use a
   no-fast-forward merge; for task work, title the merge commit
   `chore(integration): merge T<x>.<n> <short-task-name> (T<x>.<n>)`. Delete
   the task branch after merging.
