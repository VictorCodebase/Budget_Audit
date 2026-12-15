# Plan: Usability pass from user testing

This is a new milestone, **J - Usability pass**, with tasks T9.1 to T9.7. It follows the build handout's rules: one task per branch, a hard file fence, and a rescope note instead of widening scope. Your milestone letters run A to I, so J becomes tag `v2.0.0-alpha.10`.

## Updates to this document:
These are updates to different tasks listed in the document:

``` md

# Updated T9.2: Vendor identity for M-PESA

This replaces the old T9.2 ("strip account references"). T9.2 is now three sub-tasks, T9.2a to T9.2c, each with its own branch and fence.

## Design rules (logged in `docs/DECISIONS.md`)

1. **Vendor identity is the code plus the normalised counterparty name.** Transaction type ("Bill Online", "Merchant Payment") and channel words ("Fuliza", "Online", "M-Pesa") describe how you paid, not who you paid. They never affect identity.
2. **The reference is not part of identity.** It is kept on the transaction in `note`, so it stays visible and searchable.
3. **Errors lean toward splitting, never merging.** Different codes are never merged by the parser. Fuzzy matches are suggestions the user accepts.
4. **No bank-specific logic in code.** Channel words, separators and patterns are rule data.
5. **Three-layer fallback:** structured rule match, then a generic normaliser, then the raw string (today's behaviour).

Simplest-option decision: the canonical vendor string is `"<Name> (<code>)"` when a code exists, for example `Chandarana Meru Branch (5447976)`. This avoids a schema change. A name with no code stays as the name only.

## T9.2a: Contract and engine support (`ba_core`)

- **Change:** `ParsedRow` gains an optional `referenceRaw`. Rule `vendor` steps may use named captures (`code`, `name`, `reference`). The rule gains a `channel_words` list, which is data that the interpreter strips. The generic normaliser lowercases, collapses separators and drops `channel_words` and long digit runs.
- **Compatibility:** bump `engine_min` for any rule that uses the new fields, so an older app rejects it cleanly instead of misparsing. Existing rules (Equity, CSV, OFX) must keep loading unchanged.
- **Allowed:** `packages/ba_core/lib/models/**`, `packages/ba_core/lib/rules/**`, `packages/ba_core/lib/engine/**`, tests, `docs/DECISIONS.md`
- **Done when:**
  - Same code and name give the same vendor, whatever the type, channel words or separator (dash, space).
  - Different codes never give the same vendor.
  - An unparseable line comes back unchanged.
  - Old rules still pass their golden parity tests.
  - An invalid named-capture rule is rejected with a clear message.
- **Commits:**
  - `feat(core): add optional referenceRaw to ParsedRow (T9.2a)`
  - `feat(core): support named captures and channel words in vendor rules (T9.2a)`
  - `test(core): cover vendor identity invariants and fallback ladder (T9.2a)`

## T9.2b: M-PESA rule and import mapping

- **Change:**
  - Rewrite the `mpesa.json` vendor steps to capture `code`, `name` and `reference`.
  - Set `channel_words` to `Fuliza`, `Online`, `M-Pesa`, and accept `-` or whitespace between code and name.
  - Bump `rule_version` and `engine_min`.
  - `ImportService` writes `referenceRaw` into the transaction's `note`.
- **Allowed:** `assets/rules/mpesa.json`, the parity test, `lib/v2/services/import_service.dart` and its tests, `docs/DECISIONS.md`
- **Blocker risk (KI-001, rule 7):** your screenshots contain real bill numbers and a phone number, and these must not be committed. I need redacted fixture rows covering these cases, or a rescope note:
  - one vendor with unique references per transaction (the parking pattern)
  - one vendor with a repeating reference (the Equity pattern)
  - one vendor with the three Chandarana variants (Fuliza and Online, Fuliza only, dash versus space)
- **Done when:**
  - The Chandarana variants collapse to one vendor.
  - The parking rows collapse to one vendor, with each bill number kept in `note`.
  - The two Equity references stay under one Equity vendor with different notes.
  - Parity with the golden holds except for the vendor differences, which are listed in `DECISIONS.md`.
  - Re-importing a fixture adds zero rows, because `source_ref` dedupe is untouched.
- **Commits:**
  - `fix(rules): split M-PESA descriptions into code, counterparty and reference (T9.2b)`
  - `feat(v2): store parsed reference in transaction note on import (T9.2b)`
  - `test(rules): cover channel and separator variants for the same vendor (T9.2b)`

## T9.2c: Reference sub-groups on the review card

- **Change:** the review card groups by vendor. When a vendor has two or more distinct references, it shows a chip such as "5 references". The chip is collapsed by default, so it adds no noise for a vendor like parking. Expanding it lists sub-groups (by reference) that you can categorise separately. Choosing a category on the card still assigns the whole vendor.
- **Scope limit:** sub-group assignment applies to the current import only. Remembering a per-reference default needs a schema change, because `vendor_defaults` is keyed by `vendor_id` alone. That moves to T9.7, below.
- **Allowed:** `lib/v2/features/import/**`
- **Done when:**
  - A vendor with repeating references shows them as separate sub-groups.
  - A vendor with a single reference shows no chip.
  - Assigning one sub-group leaves the others untouched.
  - Widget tests pass at about 320x568, in line with T9.3.
  - Report the analyzer delta per KI-005.
- **Commit:** `feat(v2): show reference sub-groups on import review cards (T9.2c)`

## Amended T9.7 (needs your go-ahead; schema and DAO changes sit outside the earlier fences)

1. **Merge vendors:** repoint transactions, combine `use_count`, keep the best default. This cleans up vendors that were already split by earlier imports.
2. **`vendor_aliases` table:** remembers an accepted merge so future imports land on the merged vendor. It also powers the fuzzy "These look like the same vendor. Group them?" suggestion.
3. **Per-reference defaults:** remember a category per (vendor, reference), for aggregators like the Equity paybill. This is a schema change.
4. **Budget from my spending** (unchanged).

Suggested commits: `feat(data): add vendor merge and aliases (T9.7)`, `feat(data): add per-reference vendor defaults (T9.7)`, `feat(v2): add budget-from-history starting shape (T9.7)`.

## Knock-on changes to the rest of the plan

- **Order:** T9.1, then T9.2a, T9.2b, T9.2c, then T9.3 onward. T9.2a and T9.2b touch no UI, so they can run alongside the layout work if you prefer.
- **T9.4:** no change. The Needs Review rename ("Categorise (n)") applies to the chip visible in your screenshots.
- **Out of scope:** your screenshots show a "Balance mismatch found" badge on the same 407-expense import. That is probably the M-PESA Paid In defect in KI-001, which belongs to T1.6 and not to this milestone. I'd raise it as its own rescope note if it still reproduces after T9.2.

Do you approve the T9.2a contract change, and can you supply redacted rows for the three cases in T9.2b?

```

## T9.1 - Budgets apply to earlier statements (core, no UI)

**Problem.** Today a budget only covers dates on or after its `effective_from`. Testers who created their budget in a new month got no analysis for their labelled history.

**Fix.** Change the `BudgetResolver` rule. For a date earlier than every non-archived budget, use the **earliest** budget. Later versions still take over from their own `effective_from`, so version history keeps its meaning. This needs no schema change. It also covers statements imported later for older months, and v1 users after T4.7, since migrated templates become budgets with a creation-date `effective_from`.

- **Allowed:** `packages/ba_core/lib/report/**`, tests, `docs/DECISIONS.md` (one line)
- **Done when:** tests cover a transaction before the first budget (uses the first), a transaction between two versions (uses the earlier), archived budgets skipped, and no budget at all (all spend unbudgeted). Existing mid-history version-change tests still pass.
- **Owner decision, logged as the simplest option:** only the *first* budget backfills. A later edited version applies from its chosen month. Say if you want a "apply to all history" toggle on new versions too.
- **Commits:**
  - `fix(core): resolve earliest budget for dates before first budget (T9.1)`
  - `test(core): cover backfill, version boundaries and archived budgets (T9.1)`
  - `docs(build): log budget backfill decision (T9.1)`

## T9.2 - Same vendor, consistent identity (M-PESA)

**Problem.** Account or reference text in the details makes one merchant appear as several vendors.

**Fix.**
1. Tighten the ordered `vendor` steps in `mpesa.json` so account numbers, references and trailing "Acc." text are stripped and the merchant name is kept. Bump `rule_version`.
2. This only helps new imports. Re-importing old statements is deduped by `source_ref`, so existing vendors stay split. For those, plan a **merge vendors** action in T9.7.

- **Allowed:** `assets/rules/mpesa.json`, the parity test, `docs/DECISIONS.md`
- **Blocker risk (KI-001):** I can't invent transactions. I need the redacted fixtures to contain the problem pairs, or you supply one redacted example of each variant. If not, file a rescope note.
- **Done when:** the fixture's variant names collapse to one vendor. Parity with the golden holds apart from the vendor differences, which are listed in `DECISIONS.md`.
- **Commits:**
  - `fix(rules): normalise M-PESA vendor names by stripping account references (T9.2)`
  - `test(rules): add parity cases for vendor variants (T9.2)`

## T9.3 - Layout fixes on narrow screens

**Problems and fixes.**

| Issue | Fix |
|---|---|
| Add-category widget overflows when the keyboard opens | Make the sheet scroll-controlled with bottom padding equal to the keyboard inset, and wrap its content in a scroll view |
| Keyboard hides categories on the budget-values screen | Show the category name inside each row (label above or inside the field). Set field scroll padding so the focused row stays visible. Pin a "left to allocate" total above the keyboard |
| View Statement CTA falls off-screen | Pin it in a safe-area bottom bar so it never depends on content height |
| "View all transactions" label eats the transaction info | Use a compact "See all" with a trailing chevron in the section header |

- **Allowed:** `lib/v2/features/categories/**`, `budget/**`, `home/**`, `import/**`
- **Done when:** widget tests at about 320x568 with a simulated keyboard inset show no overflow, and the CTA and focused field are on screen. Manually check on an Android emulator. Windows can't reproduce thin layouts, so the Windows gate (KI-004) doesn't cover this. Report the analyzer delta per KI-005.
- **If it nears 15 files,** split into T9.3a (categories and budget) and T9.3b (home and import).
- **Commits:**
  - `fix(v2): prevent add-category sheet overflow with keyboard (T9.3)`
  - `fix(v2): keep focused budget row and category name visible (T9.3)`
  - `fix(v2): pin View Statement CTA in safe-area bar (T9.3)`
  - `refactor(v2): compact See all transactions label (T9.3)`

## T9.4 - Wording, Add Group bug, sorting

- **Rename "Needs Review".** The "needs review" button to filter and retain only the transactions that need review is not intuitive to the user. Replace with suggests to the user that clicking the button filters to retain only the transations not reviewd yet. SHould be short for thinner devices.
- **Add Group.** Adding a new group in the categories page fails. On desktop, here are the logs (may be relevant):
``` txt
To fix this, wrap the ListTile in its own Material widget, or remove the background color from the
intermediate DecoratedBox.

ListTile:
  ListTile(dense: true, selectedColor: Color(alpha: 1.0000, red: 0.4902, green: 0.8275, blue: 0.9882, colorSpace: ColorSpace.sRGB), contentPadding:
  EdgeInsets.zero, onTap: Closure: () => void from Function '_handleValueChange@1548134056':.)
DecoratedBox: DecoratedBox(bg:
    BoxDecoration(color: Color(alpha: 1.0000, red: 1.0000, green: 1.0000, blue: 1.0000, colorSpace: ColorSpace.sRGB), border:
    Border.all(BorderSide(color: Color(alpha: 0.1800, red: 0.4196, green: 0.3765, blue: 0.4549, colorSpace: ColorSpace.sRGB))), borderRadius:
    BorderRadius.circular(12.0),
      boxShadow: [BoxShadow(Color(alpha: 0.0250, red: 0.1647, green:
        0.1294, blue: 0.1882, colorSpace: ColorSpace.sRGB), Offset(0.0,
        2.0), 8.0, 0.0, BlurStyle.normal)]
      )
  )
════════════════════════════════════════════════════════════════════════════════════════════════════

...
Another exception was thrown: ListTile background color or ink splashes may be invisible.
Another exception was thrown: ListTile background color or ink splashes may be invisible.
Another exception was thrown: You have popped the last page off of the stack, there are no pages left to show
Another exception was thrown: 'package:flutter/src/widgets/navigator.dart': Failed assertion: line 4100 pos 12: '!_debugLocked': is not true.
```
- **Sort categories** case-insensitively #, A to Z in every list. Groups keep their user-defined `sort`.

## T9.5 - Gentler onboarding and budget setup

Testers couldn't recall all their spending. Because unbudgeted spend is shown as information, not an error, we can say so and lower the pressure.

1. **Discoverability.** Put a clear "+ Add a new item to your budget" button at the bottom of each group, and add an empty-state hint. A add a new budgeting group option if necessary. Avoiding using terminology here helps them know what they are doing having just picked up the application.
2. **Prompts.** Show suggestion chips for commonly forgotten categories, such as airtime and data, rent, electricity, water, transport, school fees, subscriptions, medical, giving and savings. Tapping a chip adds it. Amounts stay blank, because I won't invent defaults.
3. **Reassurance copy:** "Don't worry about missing something. Anything not in your budget shows up as unbudgeted, and you can add it later."
4. **Skippable amounts.** Allow a budget with only some lines filled in, and add "I'll finish this later".

- **Allowed:** `lib/v2/features/onboarding/**`, `categories/**`, `budget/**`
- **Done when:** a new user reaches Home with a partial budget and sees the unbudgeted callout explained. Check this against the T4.6 criteria so they still hold.
- **Commits:**
  - `feat(v2): add category suggestions and visible add button in onboarding (T9.5)`
  - `feat(v2): allow partial budgets with reassurance copy (T9.5)`

## T9.6 - Guidance for exporting statements

Add a "Where do I get my transaction's statement?" This should lead to https://victorcodebase-remote.vercel.app/docs/budget-audit# (Once a guide is written, the #... will be filled out)

- **Allowed:** `lib/v2/features/import/**`


## T9.7 - Optional follow-ups (need your go-ahead)

2. **Budget from my spending** is a new starting shape beside blank, copy last and 50/30/20. After the user imports and categorises statements, it suggests per-category amounts from their monthly average. This is the most direct fix for "I can't remember my categories", and it pairs well with T9.1.
{I approve this, but only if all the user testing concerns are resolved}

Suggested commits: `feat(data): add vendor merge (T9.7)` and `feat(v2): add budget-from-history starting shape (T9.7)`.

