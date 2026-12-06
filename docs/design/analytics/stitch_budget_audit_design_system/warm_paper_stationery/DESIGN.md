---
name: Warm Paper Stationery
colors:
  surface: '#fff7fd'
  surface-dim: '#e4d5ea'
  surface-bright: '#fff7fd'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#fcefff'
  surface-container: '#f9e9fe'
  surface-container-high: '#f3e3f8'
  surface-container-highest: '#edddf2'
  on-surface: '#211827'
  on-surface-variant: '#584046'
  inverse-surface: '#362d3c'
  inverse-on-surface: '#fbecff'
  outline: '#8c7076'
  outline-variant: '#dfbec5'
  surface-tint: '#b5195b'
  primary: '#af1357'
  on-primary: '#ffffff'
  primary-container: '#d1336f'
  on-primary-container: '#fff8f8'
  inverse-primary: '#ffb1c4'
  secondary: '#9b3e5e'
  on-secondary: '#ffffff'
  secondary-container: '#fe8eb0'
  on-secondary-container: '#792343'
  tertiary: '#006280'
  on-tertiary: '#ffffff'
  tertiary-container: '#097ca1'
  on-tertiary-container: '#f5faff'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#ffd9e0'
  primary-fixed-dim: '#ffb1c4'
  on-primary-fixed: '#3f001a'
  on-primary-fixed-variant: '#8f0043'
  secondary-fixed: '#ffd9e1'
  secondary-fixed-dim: '#ffb1c6'
  on-secondary-fixed: '#3f001b'
  on-secondary-fixed-variant: '#7d2747'
  tertiary-fixed: '#c0e8ff'
  tertiary-fixed-dim: '#7bd1fa'
  on-tertiary-fixed: '#001e2b'
  on-tertiary-fixed-variant: '#004d66'
  background: '#fff7fd'
  on-background: '#211827'
  surface-variant: '#edddf2'
typography:
  display-lg:
    fontFamily: Nunito Sans
    fontSize: 32px
    fontWeight: '800'
    lineHeight: 40px
    letterSpacing: -0.02em
  display-lg-mobile:
    fontFamily: Nunito Sans
    fontSize: 26px
    fontWeight: '800'
    lineHeight: 34px
    letterSpacing: -0.01em
  headline-lg:
    fontFamily: Nunito Sans
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 32px
  headline-md:
    fontFamily: Nunito Sans
    fontSize: 20px
    fontWeight: '700'
    lineHeight: 28px
  headline-sm:
    fontFamily: Nunito Sans
    fontSize: 18px
    fontWeight: '700'
    lineHeight: 24px
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
  body-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  currency-hero:
    fontFamily: Inter
    fontSize: 32px
    fontWeight: '700'
    lineHeight: 38px
    letterSpacing: -0.03em
  currency-hero-mobile:
    fontFamily: Inter
    fontSize: 26px
    fontWeight: '700'
    lineHeight: 32px
    letterSpacing: -0.02em
  currency-stat:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 26px
    letterSpacing: -0.01em
  currency-body:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
  label-md:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '600'
    lineHeight: 18px
  label-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: 0.04em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  gutter-mobile: 0.75rem
  margin: 1.5rem
  margin-mobile: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 1rem
  space-lg: 1.5rem
  space-xl: 2rem
---

## Brand & Style
The design system positions personal finance as an approachable, tactile ritual rather than an intimidating institutional chore. Built specifically for individuals managing personal finances in Kenya, the design system pairs strict financial integrity with the tactile comfort of high-grade stationery and artisanal ledger books. 

The mood strikes an intentional chord: "serious numbers, soft shell." It is comforting, grounding, and gently playful without ever crossing into childlike pastels or corporate sterility. 

### Core Tenets
- **Tactile Paper Aesthetics:** Interfaces borrow cues from creamy Japanese paper stocks, fountain pen ink, physical stamp marks, and neatly bound pocket ledgers.
- **Privacy-First Calm:** Interface components reinforce user sovereignty and discretion. Numbers are treated with precision, supported by gentle, confidence-building feedback loops.
- **Soft Geometry with Grounded Anchors:** Crisp hairline borders, deliberate tabular arrangements, and rounded contours create an atmosphere that feels warm to the touch yet unshakeably solid.

## Colors
The color palette establishes an intimate, ink-on-paper balance. High-contrast harsh blacks and clinical grays are completely absent, replaced by deep plum inks and warm creamy parchment backdrops.

### Palette Architecture
- **Paper Canvas (`#FFF8F1`):** A warm, protective cream background that serves as the root canvas.
- **Crisp Surface (`#FFFFFF`):** Pure white used strictly for raised cards and distinct tactile layers.
- **Tinted Panel / Surface-Alt (`#FBEFF3`):** Gentle tinted blush wash for input fields, contextual containers, active tab highlights, and hover states.
- **Hairline Border (`#EDE3E6`):** Structural 1px border that delineates paper cards and inputs against the cream ground.
- **Plum Ink (`#2A2130`):** The primary text color; an authoritative, deeply saturated plum tone with timeless legibility.
- **Muted Plum Ink (`#6B6074`):** Secondary metadata, inactive states, and helper copy.
- **Brand Stamp Pink (`#D1336F`):** Primary action color, chosen specifically to pass WCAG AA contrast against pure white and cream surfaces.
- **Soft Accent (`#FF8FB1`):** Secondary soft pink fill for celebratory accents, selection badges, and active pill tints.

### Functional Financial Semantics
- **Good / Reconciled (`#0F9D75`):** Forest jade indicating balances on track, positive cash flow, and fully matched ledger entries.
- **Watch (`#D99A00`):** Warm ochre amber for budget thresholds between 80% and 100%. Never alarming, strictly informative.
- **Over (`#C2410C`):** Terracotta clay for over-budget states. Intentionally shifts away from aggressive alert red or brand-confusing pink.
- **Sky / Informational (`#7DD3FC` / `#0369A1`):** Clear blue sky accents and deep sky ink for passive audits, sync notifications, and informational insights.

## Typography
The typographical hierarchy splits roles between warmth and accounting precision:

1. **Nunito Sans:** Assigned exclusively to headings and display titles. The rounded terminal strokes evoke friendliness, manual lettering, and approachable hospitality.
2. **Inter:** Handles all operational body text, inputs, labels, and crucially, all numeric readouts.
3. **Tabular Numerals Rule:** Every instance of financial figures must enforce OpenType tabular figures (`font-variant-numeric: tabular-nums; font-feature-settings: "tnum" 1`). Currency displays consistently lead with the ISO code and standard spacing (e.g., `KES 68,100`).

## Layout & Spacing
The layout model employs a fluid column architecture bounded by fixed mobile and tablet reading containers. 

- **Mobile Viewport (< 640px):** Single-column stack with `1rem` outer canvas margin and `0.75rem` gutters between adjacent grid blocks. Dense ledger-style compactness prevents vertical scroll fatigue.
- **Tablet & Desktop (≥ 640px):** Maximum content containment at `480px` for phone-centric workflow views or `840px` for multi-card ledger dashboards, with `1.5rem` margins.
- **Rhythm:** Internal spacing relies strictly on a 4px baseline (`0.25rem`), keeping input padding, list tile gaps, and section headers predictably cadenced.

## Elevation & Depth
Depth mimics lightweight physical paper stacked atop a desk, utilizing warm plum tinting rather than standard cold grayscale dropshadows.

### Elevation Hierarchy
- **Canvas Base (Level 0):** Flat Paper `#FFF8F1`.
- **Raised Sheets / Cards (Level 1):** Solid `#FFFFFF` surface backed by a 1px border (`#EDE3E6`) and an ambient shadow: `box-shadow: 0 2px 8px -2px rgba(42, 33, 48, 0.05), 0 1px 3px 0 rgba(42, 33, 48, 0.03)`.
- **Floating Modals & Sheets (Level 2):** Elevated interactive modals and popovers use `box-shadow: 0 12px 24px -4px rgba(42, 33, 48, 0.10), 0 4px 8px -2px rgba(42, 33, 48, 0.04)`.
- **Recessed Areas:** Input fields and empty track states are visually carved out using `#FBEFF3` background fills without inner drop shadows, maintaining a clean, modern stationery appearance.

## Shapes
The shape language uses distinct geometric tiers to balance human friendliness with structural balance:

- **8px (`rounded-md`):** Input fields, inline chips, status pills, and segmented toggles.
- **12px (`rounded-lg`):** Content cards, list containers, stat tiles, and alert banners.
- **20px (`rounded-xl`):** Bottom sheets, modal dialogs, and hero audit overviews.
- **Mascot Foundation:** Mascot containers are formed from a `48px` square with a fixed `12px` border radius, featuring two minimalist plum eye nodes (`#2A2130`) positioned over an ultra-faint 4x4 coordinate stationery grid.

## Components

### Buttons & Interactive Controls
- **Primary Action:** Solid Brand `#D1336F` fill, pure white text, 8px corner radius. Padding: `10px 18px`. Hover: darken to `#B82B61`. Active: subtle downward transform (`scale(0.98)`).
- **Secondary Action:** Tinted `#FBEFF3` surface with Plum Ink `#2A2130` label and hairline border `#EDE3E6`.
- **Text / Inline Button:** Ink Plum text with an active underline highlight and 4px touch target padding.

### Chips & Badges
- **Status Chips:** Height `24px`, padding `0 8px`, border radius `8px`.
  - Reconciled: `#0F9D75` text on `rgba(15, 157, 117, 0.1)` fill.
  - Watch: `#D99A00` text on `rgba(217, 154, 0, 0.1)` fill.
  - Over: `#C2410C` text on `rgba(194, 65, 12, 0.1)` fill.
- **Filter Chips:** 8px border radius, `#FFFFFF` background with 1px `#EDE3E6` border; selected state transitions to `#D1336F` text with `#FBEFF3` fill and `#D1336F` border.

### Inputs & Entry Fields
- Height `44px`, 8px corner radius, background `#FBEFF3`, 1px border `#EDE3E6`.
- Placeholder text in `#6B6074`.
- Focus state: Surface turns pure white `#FFFFFF` with a 1.5px `#D1336F` border.
- Currency fields display a fixed `KES` prefix in Muted Ink `#6B6074` with tabular digits.

### Cards & StatTile
- **StatTile:** Surface `#FFFFFF`, 12px radius, 1px border `#EDE3E6`. Houses a small uppercase Inter label (`label-sm`), the primary tabular metric (`currency-stat`), and an optional mini trend stamp.
- **CategoryBar:** Track height `8px`, background `#EDE3E6`, 9999px radius. Fill bar color corresponds directly to status (`#0F9D75`, `#D99A00`, `#C2410C`). Fill stops strictly at track length (clamped at 100%), with excess over-budget values indicated via an adjacent badge or numeric readout.
- **InsightCards:** Distinct contextual variants:
  - *Pace Card:* Outlines monthly run-rate with an informational sky tone stamp (`#0369A1` on `#7DD3FC`/15%).
  - *Mover Card:* Highlights sudden categorical shifts with a terracotta watch indicator.
  - *Win Card:* Celebrates adherence or surplus with a soft brand pink accent ribbon.

### Bottom Navigation Bar
- Grounded mobile nav bar with 6 equal destinations: **Home**, **Import**, **Budget**, **Categories**, **Analysis**, **Settings**.
- Background `#FFFFFF` with a top 1px border `#EDE3E6` and elevation Level 1.
- Inactive items display 20px line icons in `#6B6074` with 11px Inter labels.
- Active items display filled icons in `#D1336F`, an active indicator background pill in `#FBEFF3`, and bold font weighting.