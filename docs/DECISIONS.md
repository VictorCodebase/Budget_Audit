# Implementation Decisions

- 2026-12-06: The earliest non-archived budget backfills earlier dates; later
  versions still apply from their own `effective_from` dates (T9.1).
- 2026-12-06: Vendor identity uses structured `name` and optional `code`
  captures; references are kept separately, and channel words are rule data.
  Rules using these fields require engine version 2 (T9.2a).
- 2026-12-06: The anonymized M-PESA extracts now supply the requested vendor
  variants. The rule uses the counterparty code and normalized name for vendor
  identity, and keeps an `Acc.` reference in the transaction note. Focused
  row-level tests cover unique references, a repeated reference and the
  Chandarana channel/separator variants (T9.2b).
- 2026-12-06: Reference sub-groups and their category assignments apply only
  to the current import; remembering those choices across imports is the
  separate schema change implemented in T9.7.
- 2026-12-06: The page-extract M-PESA PDFs trigger a Syncfusion font-map
  `RangeError` in the current positioned-word adapter. Rule tests use the
  extracted redacted row descriptions; the existing full-sample PDF test
  continues to validate the supported extraction path.
- 2026-12-06: Vendor merges require explicit confirmation and cannot yet be
  undone; accepted source names become aliases for future imports. Suggestions
  require a conservative 0.88 name similarity and never cross distinct
  counterparty codes. A merge moves transactions and aliases, sums learning
  counts, and keeps the most-used category default. Reference defaults are
  keyed by vendor and exact trimmed reference; the schema migration preserves
  existing transactions (T9.7).
- 2026-12-06: "From my spending" averages category totals across the three
  most recent complete calendar months, counting months with no transactions
  as zero and excluding the current month (T9.7).
- 2026-12-06: The touched T9 Dart files have no analyzer findings. The full
  `flutter analyze` run remains at the existing baseline of 94 findings, all
  outside the T9 files (KI-005).
- 2026-12-06: Analysis defaults to the last three complete calendar months,
  falling back to all history when fewer than two complete months have data.
  The current partial month is excluded unless explicitly included and is
  never prorated (T10.1).
- 2026-12-06: Multi-month analysis sums each month's resolved budget at the
  covered end of that month. Empty months remain in the period, and each
  transaction is evaluated against the budget version effective on its date.
  No schema change was needed (T10.1a).
- 2026-11-24: Syncfusion PDF positioning is provided by
  `PdfTextExtractor.extractTextLines`, with each `TextWord.bounds` carrying
  the word rectangle and page range used to assign the page index (T1.5).
- 2026-11-25: The redacted M-PESA PDF's V1 golden is successful but empty. T1.6
  intentionally diverges by returning its detail rows, including Paid In as
  credits and Withdrawn as debits; the supplied V1 output cannot be used as a
  populated transaction oracle for this fixture.
- 2026-11-25: M-PESA receipt groups may omit repeated date/reference cells on
  later completed rows. The rule starts rows at `Transaction Status` and
  inherits only the date and receipt reference. Footer text is ignored rather
  than appended to the last transaction's details.
- 2026-11-25: Equity PDF parity is verified against the legacy golden's seven
  transaction dates and signed minor-unit amounts. The PDF positions some
  counterparty/detail words in the Money Out/In columns, so the rule marks
  those columns numeric and the table interpreter keeps amount tokens while
  moving adjacent text into particulars when an amount is present. Non-amount
  counterparty text in an otherwise empty amount column is ignored. Vendor
  names are intentionally normalized by the V2 rule; parity does not require
  the legacy vendor labels or exact description strings.
- 2026-11-25: The legacy Equity CSV golden contains no transactions because
  the V1 CSV parser reports "No valid transactions found in CSV file." T1.8
  intentionally parses the seven supplied rows with the generic CSV rule and
  fully reconciles them from the fixture's 1,324.88 Cr opening balance to its
  1,970.91 Cr ending balance.
- 2026-11-25: OFX parity covers all seven Equity and 47 M-PESA transactions by
  date and amount magnitude. The V1 OFX parser turns negative `DEBIT`
  `TRNAMT` values positive, so V2 intentionally preserves the signed source
  amounts as debit/credit directions; V2 also retains each `FITID` as
  `source_ref`. The generic rule maps its ending balance to `BALAMT`, not the
  enclosing `LEDGERBAL` tag.
- 2026-11-28: Insight thresholds start at KES 500 impact and 10% of the
  comparison baseline; fixed spend is a range within 5% of the mean across
  the last three complete periods (T3.4).
- 2026-11-28: Insight copy limits are 60 characters for headlines, 100 for
  supporting lines and 24 for action labels (T3.5).
- 2026-12-11: Supersedes the empty-month-as-zero rule from T9.7/T10.1a for
  Analysis reports: a month with no transactions is marked `noData` and
  excluded from averages and budgeted variance, while a category with no spend
  in a `data` month remains zero. Unbudgeted spend ("Not in your budget") and
  saving categories ("Set aside") never appear in good/bad variance.
  `expectedShareByDay` requires at least 2 complete `data` months with a
  budget and omits the marker otherwise. Replaced the implicit zero-month
  assertion in `packages/ba_core/test/report_read_models_test.dart`
  (`builds monthly totals and flags months without transactions as noData`)
  with explicit `MonthCoverage.noData` verification (T10.5a).
