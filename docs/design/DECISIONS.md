# Design decisions

- 2026-11-30: The owner approved the Stitch HTML references and the design
  instructions in this directory as sufficient implementation guidance; the
  missing PNG exports and per-screen spec cards are not blockers for this
  implementation.
- 2026-11-30: V2 currently stores data in local SQLite without database
  encryption. Vetoed the mockup's "Encrypted on this device" claim and lock
  imagery on accuracy grounds; UI copy says records are saved on this device
  until encryption is implemented and verified.
- 2026-11-30: Reuse the existing `fl_chart` dependency for V2 trend and
  breakdown charts rather than introducing a new charting package.
