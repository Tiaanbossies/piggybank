# Piggybank — Canonical Design System (`DESIGN.md`)
**Status:** FROZEN — v2.1 (Ledger Pocket 2.0) · **Date:** 2026-12-22
**Supersedes:** v2.0 (2026-12-21), all Phase 0 written specs, the prior external mockup notes (the 2026-08-16 mockup notes, kept outside this file), and the exploratory Stitch brief (`docs/stitch-design-brief.md` is reference-only, never canonical). What each version changed is in [History](#history).
**Change Rule:** Any change to tokens, typography, ZAR formatting, or brand rules requires a new `DEC-###` entry marked `Status: LOCKED` in `04_Projects/piggybank-redesign/DECISIONS.md`.

**How to read the status marks.**
- **SHIPPED:** the app does this in 1.0.20 (file named).
- **TARGET:** decided, but the app does not do it yet. Build towards it; never describe it as live.

A rule with no mark sets direction and says nothing about what has shipped. If a rule and a LOCKED decision disagree, the decision wins.

## Brand Constitution (locked for Ledger Pocket 2.0)

**Position:** know your real rand picture in under 2 seconds. **Metaphor:** a matte ceramic vessel on a quiet desk. Piggybank never lends, never upsells credit and never asks for a bank login.

Every screen, token and line of copy is checked against these five rules.

- **Visual:** editorial print and matte ceramic. About 90 % warm neutrals (paper, stone, warm charcoal). Money is tabular and right-aligned in rands. Deep forest is the one anchor colour. Penny is organic and matte, never a glossy toy.
- **Forbidden visuals:** rainbow chart dashboards, corporate blue, toy gloss (specular plastic, bevels), and scolding badges (a red count, or a red pill for a routine state).
- **Voice:** plain, calm, zero jargon, in South African English. "Spend" appears only in plain phrases such as "left to spend". Banned in the UI:
  - "unlock", "financial freedom", "hustle";
  - "ledger", "reconcile", "extraction", "financial event";
  - exclamation-mark hype, AI clichés ("elevate your finances"), emojis and scolding copy.
- **Penny's Rule:** Penny speaks in 18 words or fewer, and in three sentences at most.
- **Behavioural refusal:** no streak counters, daily check-in chains, or guilt-driven return nudges, in the UI or in notification copy.

**Sample data** in mockups and goldens is South African: Woolworths Food, Checkers Sixty60, Engen, Capitec, FNB, Thandiwe M. Never "John Doe" or "Acme Bank".

**Stitch mockups** guide layout, spacing, tone and feel only. The bundled fonts, `AppTokens` and `test/core/theme/contrast_test.dart` are the engineering truth.

## Brand read

Warm, calm, friendly personal finance: forest green ink on warm paper, with soft rounded
shapes. Think of a well-kept pocket notebook that's pleasant to open every day.
- It's not a cold corporate bank app (navy and blue).
- It's not a SaaS dashboard.
- It's not a gamified trading app (no confetti, streaks or badges).

Money figures are confident and tabular. Penny the piggy is the warmth: she shows up for
moments that reward finishing something, never to guilt. Dark mode is designed rather
than inverted (2026-10 visual rework).

## Colour

"Ledger Pocket 2.0" (2026-12). Every text and UI pair is checked against WCAG AA by
`test/core/theme/contrast_test.dart`, and the chart palettes and the dark tile palette are checked for
colour-vision separation (normal, deuteranopia, protanopia, tritanopia). See
`docs/visual-rework/04-visual-spec.md` §1 for the original table.

SHIPPED (`lib/core/theme/app_tokens.dart`):

| Role | Light | Dark |
|---|---|---|
| Background (paper / matte charcoal) | `#F7F4EC` | `#141311` |
| Surface (cards, sheets) | `#FFFDF8` | `#1F1D1A` (raised `#2A2723`; AppCard and envelope tiles sit on raised, 1.25:1 off bg) |
| Sunk (inputs, tracks) | `#EFEADF` | `#0F0E0C` |
| Text: ink / muted / faint | `#1F1C18` / `#5C574F` / `#6B655C` | `#EFECE4` / `#ACA79D` / `#958F84` |
| Outline (lines and UI boundaries only) | `#857E72` | `#7A7568` |
| Primary (CTA, active nav, links, progress) | `#1E5B3E`, text `#FFFFFF` | `#8FCBA4`, **dark** text `#0E2A1C` |
| Primary container (chips, pills, banners, avatar) | `#DCEBDD` / `#123A27` | `#24402F` / `#C6E6CF` |
| **Hero panel** | **light** `#DCEBDD`, figure `#123A27`, secondary `#3D6150` | tonal `#1F3A2A`, figure `#ECEAE2`, secondary `#A9C9B4` |
| Positive (income, +P/L, always with "+") | `#1E6B44` | `#8FCBA4` |
| Danger (over budget, destructive only) / container | `#A8322D` / `#F6E1DC` | `#F2A49B` / `#4A2421` |

Dark mode stays warm matte charcoal. No forest-tinted surfaces.

Primary is used for actions and progress, never as a large fill. The hero is the one
tinted panel per screen. Danger is reserved for over-budget states, destructive
actions and errors (a failed load, a wrong PIN, a field error). Ordinary spending renders in ink, and a budget at 84 % is not red. An investment
loss is ink with "−", not red (SHIPPED, `lib/features/portfolios/asset_class_style.dart`).

- **Count badges** (the notification bell, the review count) use `primary` with `onPrimary`
  text through `badgeTheme`, not Material's error red.
- **Interaction states** are ink state layers, applied by the theme to buttons, icon
  buttons, chips and list tiles: hover 4 % light / 6 % dark; pressed or focused 10 % /
  12 %. `AppCard` ripples in primary at 8 %.
- **Chart series** (SHIPPED, `chartSeries` in `app_tokens.dart`): forest, ochre, clay, sage,
  violet. Violet is only for the comparison chart.
  - Light: `#1E5B3E`, `#B9822E`, `#9A5B3F`, `#6E9579`, `#7A5C99`.
  - Dark: `#8FCBA4`, `#E3B866`, `#E0A283`, `#6CA6B0`, `#B7A3E8`. Slot 4 is mineral teal
    (tile `#1C3136`), not sage. Sage sat within ΔE 0.021 of forest under deuteranopia, and
    teal holds ΔE 0.044 or more across the chart's worst pair.
  - Rule: each series is at least 3:1 against the surface, and the set passes the
    colour-vision separation test. Series are not required to be 3:1 against each other.

## Typography

**Three typefaces (DEC-029, TARGET).** Each has one job:

| Typeface | Used for | Never for |
|---|---|---|
| **Newsreader**, upright, w500 and w600 | `headlineLarge`, `headlineMedium`, `headlineSmall` only. `headlineSmall` 24/30 is the floor | money, controls, labels, body, or anything under 24/30 |
| **Nunito Sans** | body, row and section titles, non-interactive labels, overlines, Penny's replies | money, controls |
| **Plus Jakarta Sans** | every money figure and percentage, controls (buttons, chips, tabs, nav labels), the 20/26 app-bar title on pushed screens | body |

*Practical UI*, ch. 5, supports a second typeface for headings only. The third is a founder exception (DEC-029).
Tab-root titles are set in `headlineSmall` (`lib/shared/widgets/tab_app_bar.dart`), so they take Newsreader when it lands.

- **SHIPPED today** (`lib/core/theme/app_theme.dart`): two typefaces. Plus Jakarta Sans sets headlines, titles and money. Nunito Sans sets body and every label, including buttons, chips and nav labels. Newsreader is not bundled.
- **Bundled weights** (SHIPPED, `assets/google_fonts/`): Plus Jakarta Sans 400, 600, 700, 800; Nunito Sans 400, 600, 700.
- **Banned:** Cabinet Grotesk, Satoshi, Inter, and any serif other than Newsreader.
- **No inline `fontSize:` overrides** in feature code (TARGET; some screens still have them). Use a text-theme role or a money role.
- **Home weights (DEC-018, TARGET):** titles in the low band (400/500), amounts in the high band (600/700). Nunito Sans has no bundled w500, so Home titles use w400. Shipped Home titles are w600 and w700.

**Text scale** (size/line/weight; sizes and weights SHIPPED, `app_theme.dart`):
  - display 40/44/800, hero money (and the sign-in wordmark)
  - headline 28/34/800, headlineSmall 24/30/800 (w500 or w600 once Newsreader lands, TARGET)
  - title 20/26/700
  - titleMedium 16/22/700
  - titleSmall 16/22/600 (row titles: one step lighter than titleMedium)
  - body 16/24/400
  - bodySmall 14/20/400
  - label 14/20/600
  - overline 12/16/700, +6 % tracking; caps are TARGET (labels show in mixed case today)

**Text scaling:** SHIPPED, the app clamps the system text scale at 1.3 (`lib/app.dart`). TARGET: body and UI copy hold up to 200 % at 360 dp.

### Money

- **Every money figure uses tabular figures** (DEC-019). `moneyTextStyle()` and `moneyRowStyle()` in `app_theme.dart`, and `MoneyText` (`lib/shared/widgets/money_text.dart`), are the shared ways to set one.
- **Rand format (DEC-019), SHIPPED** (`lib/core/format/money.dart`): `R 1 245,50`. The spaces are U+00A0, the decimal is a comma, and cents are always two digits. The minus is U+2212 and sits before the R: `−R 648,50`. Never a dot decimal, a comma for thousands, an ASCII hyphen or a breaking space.
- **Signs:** income carries "+" in positive; spending carries "−" in ink; a transfer has no sign (SHIPPED, `lib/features/transactions/widgets/signed_amount.dart`).
- **Alignment:** right-aligned in every list and table (DEC-019). TARGET for the Projected income table on Portfolio detail, which is left-aligned.
- **Home's hero shows cents, on purpose** (SHIPPED, `lib/features/dashboard/widgets/left_to_spend_hero.dart`; DEC-029 lock note). It is the figure people check, so it matches the rows below it to the cent. This replaces v2.0's "no cents" rule. Hero cards on other screens still round to whole rand (SHIPPED, `lib/shared/widgets/hero_metric_card.dart`).
- **Money scale** (Plus Jakarta Sans):

| Role | Size/line/weight | Status |
|---|---|---|
| hero | 40/44 w800 | SHIPPED as `displaySmall` |
| title | 22/28 w700 | TARGET |
| row | 16/22 w700; 14 px only in dense tables at 360 dp | SHIPPED at 16 and 14 (`MoneySize`). TARGET: the 22 line height, and 14 kept to dense tables. Invest and holding rows use 14 at every width, and some rows still use 15 |
| caption | 13/18 w600 | TARGET |

- **The hero figure never wraps (TARGET).** It steps down with `FittedBox(fit: BoxFit.scaleDown)` and a local text-scale cap of about 1.35 to 1.4. The shipped figure is a plain `Text` and can wrap.

## Spacing, shape, elevation

- **Spacing:** a 4 dp base, with steps 4/8/12/16/20/24/32/40.
  - Gutter 16, card padding 20, gap between rows 12.
  - Gap between sections 24, always larger than any gap inside a section.
  - On Home the gap between blocks is at least twice the gap inside one (DEC-020). TARGET: envelopes to Savings, and Savings to Net worth, are 12 dp today.
- **Layout constants:**
  - Touch target 48 dp minimum.
  - Row minimum 64 dp. SHIPPED (`GroupRow.minHeight`, `lib/shared/widgets/group_card.dart`).
  - FAB inset 96 dp. SHIPPED (`AppSpace.fabInset`) on Plan and Transactions. TARGET elsewhere: Accounts, Assets, Liabilities, Portfolio detail and the RA and TFSA screens use 88.
  - One home for all three in code: TARGET.
- **Radius:**
  - Cards, envelope tiles and hero: 24.
  - Sheet top corners: 28.
  - Category tiles and popup menus: 14.
  - Chips, buttons, inputs, segmented controls, banners and the FAB: full pills.
- **One card per group, not per row** (2026-10; reverses 2026-08). Rows inside a group are separated by space, so Home and lists stop reading as a stack of identical boxes. The rows have no fill of their own. Never a card inside a card.
- **Elevation, dark:** no shadows. Depth comes from tonal steps: `surface`, then `surfaceRaised`.
- **Elevation, light:** shadows are forest-tinted, never grey.
  - Level 1, `0 4 16` at 8 %. SHIPPED on every `AppCard`, including the hero (`lib/shared/widgets/app_card.dart`).
  - Level 2, `0 8 24` at 12 %. The token exists but nothing uses it. The FAB draws Material elevation 3 (SHIPPED, `app_theme.dart`).
  - **Home (DEC-020, TARGET):** only the log button is raised. Shipped Home is the reverse: every card has a shadow and the log button has none.
- **Envelope tiles** have no border and no shadow in either mode (DEC-021, DEC-028). SHIPPED (`lib/features/dashboard/screens/dashboard_screen.dart`).

### Open gap: light-mode edges

**Card shadows stay in Light until this gap is closed.** Do not carry out DEC-020's shadow removal first.

| Light, measured | Against `bg` |
|---|---|
| Card or envelope tile, no shadow | 1.08:1 |
| The same card in Dark, for comparison | 1.25:1 |

- **What it affects:** envelope tiles have this edge today. Savings, Net worth, Needs attention and Recent transactions would join them once their shadows go.
- **What it does not break:** text on these surfaces still passes AA. WCAG 1.4.11 asks 3:1 only of a boundary that is needed to identify a control, and each tile is identified by its name and amount. This is a visibility gap, not a failed criterion. No warm-neutral step can reach 3:1 here.
- **Proposed fix (TARGET, needs a new LOCKED decision):** take `bg` one step down, from `#F7F4EC` to `#F3EFE5`, and change nothing else. Tiles and cards rise to 1.13:1 with no border and no shadow, so DEC-020, DEC-021 and DEC-028 stand as written. The lowest text pair on the new `bg` is faint at 5.02:1.
- **Its cost:** the hero panel drops from 1.13:1 to 1.08:1 against `bg` (its green hue still separates it), `sunk` drops from 1.09:1 to 1.04:1, and every light golden changes. A deeper step, `#EFEADF`, takes the hero to 1.03:1, so stop at one.
- **High-contrast fallback (TARGET):** DEC-021 allows a 1 dp outline when the system asks for more contrast. `outline` is 3.66:1 on `bg`. Flutter reports that setting on Android from API 34.
- **Check on a phone in daylight** before locking either.

## Iconography

Material Icons sit inside a **40 dp rounded-square category tile** (radius 14).
SHIPPED (`lib/shared/widgets/category_tile.dart`). Rows with no category use a circular
chip in the primary container (`lib/shared/widgets/icon_chip.dart`). Budget cards use the circular
chip too, though they have a category (TARGET: the tile).
- **Tile colour comes from the category family**, so rows carry identity without relying on colour alone:
  - forest: food, income
  - ochre: transport
  - clay: dining, shopping
  - sage: bills, health
  - neutral: other

  The hexes are `tiles` and `tileIcons` in `app_tokens.dart`. The table in spec §1.3 predates the warm charcoal palette.
- **The unknown-category fallback** is a neutral tag icon, never an arrow (an arrow read as income). A transfer shows two-way arrows.
- **No background textures.**

## Navigation

Material 3 `NavigationBar` (bottom, 5 tabs: **Home, Transactions, Plan, Invest, Penny**;
UX rework 2026-10). SHIPPED (`lib/core/router/app_shell.dart`). The active tab's icon sits on
a primary-container pill with an ink label; inactive tabs are muted. Re-tapping the active
tab pops it to its root; each tab keeps its own stack and scroll position. No sixth tab, no
"More" tab and no custom navigation.

**Top app bar has two patterns**:
- **Tab-root screens** (all five tabs) use the shared `TabAppBar`: a circular avatar
  (top-left) that opens **Settings**, the title, then at most two labelled actions plus
  an optional overflow menu. **The notification bell is on Home only** (QA pass 1,
  2026-10-12), as Home's one action. It opens the inbox (`NotificationsInboxScreen`)
  and carries an unread badge. It hides when every kind is switched off in Settings →
  Notifications. It was removed earlier because nothing was behind it; a control that
  looks tappable and does nothing still isn't allowed.
- **Pushed/detail screens**, including **Settings** (now above the tabs, not one of
  them): back-arrow + screen-name title.

## Signature components (used consistently across the app)

1. **Hero metric card:** full width, radius 24, level 1.
   - In light mode it's a **light** primary-container panel (`#DCEBDD`) with dark forest text. In dark mode it's the tonal `#1F3A2A`.
   - It holds an overline label, a display figure that counts up, an optional pill progress bar, and one line of context.
   - Used once per screen, leading its content. No gradient.
2. **Compact stat strip** — a horizontal row of 2-3 small stat blocks (e.g. "Income" /
   "Expenses" this month), each just a label + bold figure, no borders between them, just
   spacing.
3. **Group card:** one card per group of rows, radius 24 (2026-10; replaces the per-row card).
   - Each row is at least 64 dp: a category tile, a title and muted subtitle, then a trailing tabular value or chevron.
   - Pressing a row highlights it in `sunk`.
4. **Progress card** — one card per item, holding: title + a small rounded percentage
   pill (primary container, or danger container only when over budget) on one row, a linear
   progress bar beneath it (never a ring), then a muted footnote line
   ("R 1 240,00 / R 2 000,00" or "Over by R 450,00"). Used for Budgets, Goals, and Home's
   Needs attention card. SHIPPED (`lib/shared/widgets/progress_card.dart`).
5. **Envelope tile** (DEC-028) — Home only. Full width, `surfaceRaised` fill, radius 24, no
   border, no shadow. Name on the left, amount on the right, a 6 dp bar under them on a
   `sunk` track. Over budget reads in words, "−R 180,00 over", so colour never carries the
   state alone. SHIPPED (`_VesselTile` in `dashboard_screen.dart`).

**Actions:**
- One primary pill button per screen. Secondary actions are outlined or text buttons. TARGET on first-run Home, which shows two: "Import a statement" and "Add".
- Destructive settings actions are danger text buttons (TARGET; Log out ships as an outlined danger button in `lib/core/router/placeholder_screens.dart`).

## Motion and mascot moments

UX rework spec §3, all built from `AppMotion` tokens and **instant, static or a short fade under the
OS reduced-motion setting**. Reusable pieces live in `lib/shared/motion/`.
- **Transitions:** tab switch fade-through (incoming half: fade + 0.92 → 1 scale, 160
  ms); container transform from account, portfolio and Net worth rows into their
  screens; shared axis X between Plan segments; shared axis Z for Settings.
- **Feedback:** hero figures count to a new value (400 ms, tabular figures); progress
  bars animate their fill; the row a sheet just saved tints and fades (600 ms after the
  sheet closes); standalone cards press to 0.97 (Home's envelope tiles and
  recent rows have none of these three yet); review swipes reveal Confirm (green) or
  Discard (neutral grey, not red), with a light haptic.
- **Deletes:** single-row deletes hide the row behind a 4 s Undo snackbar instead of a
  confirm dialog. Holdings, portfolios, liability payments and log out keep their
  confirms. Assets and liabilities follow the same rule, and their value leaves the net
  worth figures while Undo is showing (`assets_screen.dart`, `liabilities_screen.dart`;
  merged in #131 after 1.0.20, so live from the next release).
- **Mascot moments.** As of 2026-10, these use the **transparent cutouts** in `assets/penny/` and have no circle clip.
  - **Celebrating:** when the review queue is cleared, or a goal is first seen complete.
  - **Thinking:** a 2 px bob while Penny replies, and on the forgot and reset password screens.
  - **Sleeping:** no assigned moment once Home's quiet-day line is removed (DEC-030, TARGET).
  - **Welcoming:** on the empty Transactions, Goals and Savings screens, in Penny's chat, and on login, lock and onboarding.
  - A pop plays at most once a day per kind; a goal's pop plays once ever.
  - **Never on over-budget, missed-target or error states.**
- **Penny on Home (DEC-016, DEC-030; TARGET).** Her image never appears on Home. She has one
  place, a line of text at the foot:
  - no card, no cutout, 18 words or fewer;
  - only when a number needs translating into a decision, otherwise nothing;
  - a quiet day shows nothing: no picture, no line, no placeholder;
  - read to screen readers like any other text (supersedes DEC-018's silent-until-expanded);
  - shown only when spending is at 80 % or more but not over, something was spent today, and
    days remain after today.

  The app still shows sleeping Penny in the hero and celebrating Penny on the Savings card,
  and has no foot line.
- **2026-10 additions** (spec §1.7, §1.8, §5):
  - Springs for press, settle and pop. Pop is mascot-only, with overshoot capped at 6 %.
  - A 30 ms stagger on first list load, after skeletons (`skeletonizer`).
  - A haptic vocabulary: `selectionClick` for selection; `lightImpact` for save, confirm and threshold; `mediumImpact` for delete and goal reached; none on errors.
  - **Home is stricter (DEC-024):** one `lightImpact` when a new log is saved, and nothing else from Home's own content. SHIPPED for logs and edits (`dashboard_screen.dart`). TARGET: pull-to-refresh, the Savings celebration, deleting or undoing from a recent row, and saving a first budget from the hero still buzz.
  - Every one of M1–M42 has defined feedback. Four rows keep Flutter's built-in motion
    under the theme's styling: the sheet slide (M7), the field error (M10), the dialog
    (M17, a fade without the 0.96 scale) and the snackbar (M38). See
    `docs/visual-rework/05-build-audit.md`.
  - Penny's chat: speech bubbles with a tail toward the speaker; thinking Penny bobs in
    the reply slot, and "Still working on it…" appears after 10 s.
  - Onboarding: welcoming Penny at 180 dp on every page; the active page dot is a 24 dp
    pill that stretches across on `springSettle`. The last page asks for one number, the
    month's pot, with "Save pot" and "Skip for now" (DEC-026). SHIPPED
    (`lib/features/onboarding/screens/onboarding_screen.dart`).

## Screen-by-screen direction

> The 2026-10 visual treatment of each screen (palette, grouping, Penny placement, motion)
> is in `docs/visual-rework/04-visual-spec.md` §4. Where that spec and this file disagree,
> this file wins.

### 1. Login / Register
As built (2026-10): one shared `AuthLayout` for log in, register, forgot, reset and lock.
Welcoming Penny as a 140 dp cutout fades in once (thinking Penny on forgot and reset),
then the "Piggybank" wordmark in primary, a one-line subtitle, and the form in a card:
sunk pill fields and one primary pill button whose label turns into a progress ring
without changing size (M9). A plain-text link toggles between log in and register.
Biometric/PIN unlock reuses the same layout; a wrong PIN shakes and turns the PIN boxes
danger for 600 ms, with no haptic (M33). Success gives one light tap and the shell rises
in on shared axis Y (M34, M35).

### 2. Bottom-nav shell
5-tab `NavigationBar` as specified above. Tab-root screens get `TabAppBar` (avatar ·
title · labelled actions); pushed screens get back+title. A tab switch fades the new tab
in from 0.92 scale (see Motion).

### 3. Dashboard / Home
One job: tell me whether I'm okay this month (DEC-001). Fixed order, no customisation
(DEC-031). The order is SHIPPED (`lib/features/dashboard/screens/dashboard_screen.dart`)
except item 8.

1. **Banners**, only when there's something to act on.
2. **Hero: Left to spend · {Month}**, the sum of what's left across top-level budgets, with
   cents. SHIPPED (`left_to_spend_hero.dart`), except where marked.
   - A tier word sits above the figure at a fixed height: On track, Near the line or Over (DEC-016).
   - "Spent today R … · N days left" is one fixed line under it. Tapping the hero opens Plan › Budgets.
   - Over budget, it becomes an error-container card ("Over by R …"); red is reserved for that state.
   - With no budgets, it shows "Spent this month" and a "Set a monthly budget ›" link.
   - A 24 dp status slot is always reserved. If a refresh fails, the last figure stays, with a plain status line and one retry button (DEC-025). TARGET: keep that figure across a cold start; it is only held in memory today.
   - Quiet days show nothing extra (DEC-030, TARGET).
3. **Envelopes** (DEC-028): separate tiles in a single column, directly on `bg`. No outer card, border or shadow.
   - Most recently used first (DEC-006). SHIPPED for categories in the last five transactions; the rest keep budget order.
   - Four tiles, then "See all" (DEC-005). TARGET: the app shows every top-level budget.
   - A tap opens that envelope's detail and back keeps the scroll position (DEC-008). TARGET: a tap opens Plan › Budgets.
4. **Savings** (target, gap or "target met this month"). It keeps its icon when the target is met (DEC-030, TARGET).
5. **Net worth**, which opens the Net worth hub.
6. **Needs attention:** one card, in priority order: the most over-budget category, a
   budget at 80 % or more, a goal in progress. Never a completed goal; nothing when
   none applies.
7. **Recent transactions**, newest first, in one group card with "See all".
   - Plain rows: date, place, amount (DEC-009). TARGET: the app also shows a category tile and the category name.
8. **Penny's foot line** (DEC-030, TARGET). See Motion and mascot moments.

**Log button:** a full-width primary pill pinned under the scroll area, 48 dp tall and 8 dp
clear above and below (DEC-022). SHIPPED (`_HomeLogBar`).

**After a log is saved:** one in-place transition once the server confirms, praising the
recording and never the amount (DEC-027). TARGET.

Savings, Net worth and Needs attention stay for now. While they do, DEC-022's check that the
first transaction row is above the fold is waived (DEC-031).

The quick-link tiles, the cashflow strip and the Trends card left Home; their
destinations live in the Net worth hub, Transactions and Plan.

### 4. Accounts
A hero metric card ("Total balance", a client-side sum) above the list. Active accounts render
as rows in a group card (institution as muted subtext, balance trailing). Soft-deleted (deactivated)
accounts render in a collapsed "Inactive" group beneath active ones, matching the
backend's soft-delete/restore semantics — never just hidden with no way back in. A pill
"+ Add account" CTA as a persistent FAB.

### 5. Transactions — list + detail/edit
List: a filter chip row (All/Income/Expense/Transfer, then Filter for account, date and
category), then rows in group cards, grouped by date. SHIPPED
(`lib/features/transactions/screens/transactions_screen.dart`). Day headers are muted
overlines with the day's total on the right. Each row: category tile + merchant/
description, category as muted subtext, amount trailing: income in positive green with "+",
expenses in ink with "−", as in `signed_amount.dart`. Expense red was retired on 2026-09-01
and is not the convention.
Tapping a row opens the detail/edit bottom sheet. Reimbursement-linking and transfer-pair
badges (small pill tags) below the amount are TARGET: neither exists in the app.

### 6. Plan: Budgets
Plan (UX rework) hosts three segments, Budgets · Goals · Savings, which slide in segment
order. The month switcher sits under the Plan app bar while Budgets is showing, and a
"See trends ›" link follows the list. A "Total spent" summary leads, then progress cards
(see Signature components), one per top-level category.
Sub-categories render as indented progress cards under their parent (one level of
indentation for mobile clarity rather than infinite nesting). Over-budget rows use the danger colour
on the progress fill, the percentage pill, and the "Over by R …" footnote — not a
full-row red background.

### 7. Plan: Goals and Savings
Goals: same progress-card pattern as Budgets (title + percentage pill + linear bar + "R …
saved / R … goal" footnote), in-progress goals first by target date, completed goals folded
into "Completed (n)". The Savings segment holds the savings plan (target, gap, recurring
costs and their suggestions), which used to be a pushed screen from Settings.

### 7a. Net worth hub
Pushed from Home's Net worth card (it grows into the screen). A Net worth hero with its
trend, then rows for Accounts, Assets (total), Liabilities (total) and Loan calculators:
the destinations that used to be Home's quick-link tiles.

### 8. Invest tab-root (built; verified live 2026-08-28)
Hero metric card for **Total value** with "+R … if sold today" beneath the figure, then
a stat strip: **Gain if sold today** / **Year's dividends** / **Portfolios** (plain words
replaced "Unrealized P&L" and "YTD dividends" in the 2026-10 close-out). Below: an
**allocation donut** with a legend (colour swatch + asset class + percentage); the pushed
Portfolio detail screen uses a stacked bar instead. Below: a "Top holdings" group card
(3 rows, "See all"). Below: a "Your portfolios" list — **TFSA, Retirement Annuity, and
General Portfolio all appear as plain rows in this one list**, not as separate dedicated
screens.

### 9. Portfolio detail (highest complexity — most design attention warranted, not mocked)
Top: hero metric card for total portfolio value, with "… if sold today" beneath it.
Below: a simple allocation block (horizontal stacked bar, not a donut, for mobile-width
legibility) with a compact legend beneath it (colour swatch + asset class + percentage).
Below: a group card of holdings, each row: ticker + name, a small inline sparkline
(accent-coloured, minimal axis chrome) replacing a full chart per row, current value
trailing, day-change as a small percentage beneath it: up is "+" in positive green, down is
"−" in ink. Red stays reserved for over budget and destructive actions, so a price fall is
not red. SHIPPED (`lib/features/portfolios/screens/portfolio_detail_screen.dart`).
Tapping a holding opens a detail sheet: price history as a
single clean line chart (accent-coloured line, no grid), then dividend history as a
row list beneath it, then a "Sell" pill action. Ticker autocomplete/add-holding flow
reuses the same search-field pattern as any other search in the app — no bespoke
component, to keep this already-complex screen from introducing new patterns nobody else
uses.

## What's still not covered

Assets, Liabilities, Calculators, Expenses summary, the consent screen and the CSV import
wizard have no section of their own here. They inherit the shared components above. There is
no component-by-component Figma specification.

## History

Superseded text, kept short. The full v2.0 file is in git at `530cab8`.

- **v2.1, 2026-12-22.** Reconciled with DEC-028 to DEC-031 and with app 1.0.20.
  - Envelopes: "inside one `GroupCard`" (DEC-017, item 1) became separate tiles (DEC-028).
  - Type: Plus Jakarta Sans for headlines and titles, and Nunito Sans for buttons and chips, gave way to three typefaces (DEC-029).
  - Hero money: "no cents" became cents on Home (DEC-029 lock note).
  - Penny: v2.0 allowed one exception, sleeping Penny beside "Quiet day so far" in the hero. It is withdrawn, along with her savings-target moment on Home (DEC-030).
  - Home order: the savings card came straight after the hero. The order is now DEC-031's.
  - Corrected to match the app: rand examples, the investment-loss colour, the icon set, Transactions filters, level 2 shadows and the mascot asset notes.
  - Removed: the quick-link tile component, which no screen uses.
- **v2.0, 2026-12-21.** Ledger Pocket 2.0: warm charcoal ink and the matte charcoal dark palette.
- **Revision — 2026-10, visual rework, "Ledger Pocket"** (spec `docs/visual-rework/04-visual-spec.md`, approved 2026-10-10). Warm paper and forest green replaced white plus one green. Plus Jakarta Sans and Nunito Sans replaced Manrope. The green gradient hero, the per-row cards and the circle-clipped mascot were retired. Penny became four transparent cutouts.
- **Revision — 2026-10, UX rework** (spec `docs/ux-rework/04-spec.md`, approvals A1–A6). The five tabs became Home, Transactions, Plan, Invest and Penny, and Settings moved to the avatar. Home's hero became Left to spend. The Plan host and Net worth hub were added.
- **Revision — 2026-08-16, delivered mockups.** Nine light-mode mockups replaced the original Phase 0 written spec. They brought in the piggy mascot and dropped the monospaced money face.
