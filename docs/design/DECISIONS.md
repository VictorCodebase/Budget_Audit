# Design decisions

# Onboarding design decisions

Every veto is listed with its ground. Grounds: **Rescope** (not supported by view model/services), **Inconsistency**, **Language** (design language), **Theme**, **Missing**, **Incorrect**, **Technical**, **Icons**.

## Flow-level
1. **Step counts** (1 of 4 / 1 of 5 / 3 of 3 …) — Inconsistency. One counter over the real path (4 steps local-only, up to 8 with backup).
2. **Order**: kept welcome → backup choice → account → ledger. The statement moves after the budget (it cannot be sorted into categories that do not exist yet) — Inconsistency.
3. **"Save Draft", duplicated headers/footers** (welcome, spend, budget) — Rescope. No draft persistence exists; the ledger is saved once, on "Save my budget".
4. **Trailing arrows and check icons on buttons**, mixed Back styles — Language. No trailing icons; Back is always arrow + text.
5. **Mobile-only top bar** ("Account Audit Setup", "Income Baseline", profile avatar) — Incorrect (income and profiles are not in v2) / Inconsistency.
6. **Mascot eye-tracking scripts, "mascot · working/thinking/proud" labels** — Rescope / mascot rule. Placeholder image; emotions are code comments.
7. **Back is hidden** after the vault exists (categories) and after the ledger is saved (statement) — Rescope; edits happen in Categories/Budget.
8. **Dark mode**: `dark-mode-reference.html` was not in the bundle. Dark palette is derived (`onboarding_tokens.dart`). Please supply the reference.
9. **Palette**: DESIGN.md prose canvas (#FFF8F1) differs from its YAML and the screenshots (#FFF7FD). YAML used.
10. **Skipping sources of truth**: all example data in the mockups (names, passwords, 42 payments, KES amounts) is not used anywhere.

## Per screen
- **Welcome**: "about two minutes" and "everything stays on this device" — Incorrect (backup exists; gate says ~3 min). "I already use Budget Audit on another device" — Rescope; shown only when a restore handler is supplied.
- **Email**: a six-digit code is promised but no entry screen exists — Missing. Added as a second phase of the same step, with resend and "use a different email".
- **Password**: mobile "Skip" — Rescope (the vault needs a password). "Master Password", "Zero-Knowledge Storage" stamp — Technical. "…encrypted vault right on this phone" — Incorrect (the local database is not encrypted; the backup is).
- **Recovery phrase**: "Physical master key / Index 01-12", "Archival ledger key", "The Stationery Rule" — Technical / Inconsistency. **Copy All** — Inconsistency (desktop lacks it) and a clipboard leak; removed. **Skip for now** — Rescope. Checkbox replaced by the single "I've written them down" button.
  - **Owner decision:** the confirm-selected-words step is skipped. This deviates from KEY_MANAGEMENT.md §2 rule 6 and the build plan §7.4. Re-add it there if you change your mind.
- **Locking up**: "zero-knowledge keys" — Technical. "Hardware-level encryption · Private to this browser" — Incorrect. "Saving your encrypted backup" / "Moving your budget in" — Incorrect: nothing exists to move at that point. Replaced with four stages the vault service actually reports. "Encrypting" chip → "Working". Failure state added — Missing.
- **Statement**: "Drop a statement here" — Rescope (needs `desktop_drop`, not approved). "Kenyan Banks (Equity, NCBA, KCB)", "Bank-grade offline isolation" — Incorrect. Supported: M-PESA, Equity, CSV, OFX. Skip vs Not now — Inconsistency.
- **First look**: category bars, "Over by KES 3,600" etc. — Rescope. They need payments assigned to categories, which happens in Import. Replaced by a reading summary (payments found, reconciliation, date range) inside the statement step; the first look returns on Home (T4.5).
- **Spend**: group icons (mobile), "Essentials" tag — Icons / Inconsistency (groups are user-defined). "Add your own" missing on mobile — Inconsistency, restored. Preselection 12 vs 14 — Inconsistency; all suggestions preselected. Sparkle + "Nice and tidy" / "We'll organize your M-Pesa receipts accordingly" — Icons / Incorrect. "Next (12)" — Language.
- **Budget**: per-category icons — Icons (custom categories would need one). "Planned category / Target allocation / Total monthly commitment / ritual" — Technical. "Let's see how it goes." pill — mascot voice, removed.
- **All set**: backup and no-backup messages shown together — Incorrect, now conditional. "Your data is encrypted" — Incorrect (backup only). "Ledger Initialized", "Personal Folio • KES Secured" — Technical.

## Build decisions (also add to docs/DECISIONS.md)
- Auth is email one-time code, so the only password is the vault password. If T6.2 chooses password auth, the email step changes.
- First budget: name "My budget", period monthly, `effective_from` = first of the current month.
- Set aside categories have `is_saving = true` and no group.
- Split mode fills rows; editing a row switches back to manual.
- Tests live in `test/v2/features/onboarding/` (outside the T4.6 fence; needed to test it).
- Fonts (Nunito Sans, Inter) and `assets/images/300x300.png` must be declared in pubspec.yaml (outside the fence).