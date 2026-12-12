# Vertex: product, UX and technical concept

Version 1.0 · as of 2026-11-28 · Status: specification of Vertex 1.0, kept in step with the code

> **For the implementing agent:** This document is the single source for product, UX and architecture decisions. Where something is marked as a **decision**, it is not discussed again. Where something is missing, choose the simplest solution that fits the principles in chapter 3. Sections marked **[MVP]** belong to the first release; **[1.x]** and **[Vision]** are only prepared for, meaning not blocked but also not implemented.

---

## Contents

1. Product vision
2. Target group and use cases
3. Core principles of the UX
4. Information architecture and navigation
5. Screens
6. Operating concept of the calculator
7. Mathematical input and display
8. Graphing UX
9. Design system
10. Technical architecture
11. Data models and central components
12. MVP scope
13. Roadmap after the MVP
14. Technical risks
15. Open product decisions
16. Recommendations for the implementation
Appendix A: Grammar and syntax · Appendix B: Test cases · Appendix C: Glossary

---

## 1. Product vision

**Vertex is a scientific and graphing calculator that understands expressions, not just keys.**

Classic calculator apps emulate hardware: one display, one line, modes. Vertex starts from the smartphone:

- **The expression is the central object.** Everything you enter is a mathematical expression. It can have a value (calculation), depend on `x` (function) or get a name (variable, function).
- **One expression, three views:** *value*, *graph*, *table*. Whoever types `x² − 2` does not need a graph mode. The expression already is a function, and one tap turns it into a graph or a table of values.
- **Writing as on paper.** Fractions, roots and exponents appear in two dimensions as you type, without the detour via `(1/(x+2))`.
- **Feedback while typing.** A definition says what it defines, and an expression with `x` shows its graph while you type. The value appears with `=`, as on a pocket calculator.
- **A calm precision instrument.** The interface is almost monochrome. Color carries meaning (functions, errors, focus) and is not decoration.

**Positioning statement:** *"The calculator you would invent for the smartphone today: as fast as a pocket calculator, as clear as a good textbook, as direct as a graph on paper."*

**Non-goals:**
- no emulation of Casio, TI or HP devices: no ALPHA layer, no separate modes for graph, table or equations
- no CAS in the MVP
- no exam mode in the MVP (open decision, see chapter 15)
- no accounts, no cloud sync in the MVP

---

## 2. Target group and use cases

### 2.1 Target groups (prioritized)

| # | Group | Need | Consequence for Vertex |
|---|-------|------|------------------------|
| 1 | **Secondary school students** | Trigonometry, powers, plotting functions, finding zeros/extrema | Graph + POIs in the MVP, DEG as the default, understandable error messages |
| 2 | **University students (STEM, business)** | Quick intermediate calculations, defining functions, scientific notation | Variables, `f(x)`, Sci/Eng format, RAD by tap |
| 3 | **Technical users** (engineers, developers, trades) | Precise numbers, unit prefixes, history, reuse of results | Eng format, value chips, history, copy |
| 4 | **Everyday use** | Percent, tips, discounts, quick calculations | Percent logic, large keys |

Everyday use sets the **base speed** of the app: for `12 × 4.5` Vertex must not be slower than the system calculator.

### 2.2 Most important use cases (MVP acceptance criteria)

| ID | Use case | Expected flow |
|----|----------|---------------|
| UC1 | Quick calculation | Open the app → `12×4.5` → `=` shows the result and commits it to the history. At most 6 taps, no mode switch. |
| UC2 | Continue with the result | After `=` you type `÷2` → automatically `ans ÷ 2`. |
| UC3 | Enter a fraction/root naturally | `1 □/□ x + 2` gives a real fraction, `√` creates a root with the cursor in the radicand. |
| UC4 | Trigonometry | `sin(30)` in DEG → `= 0.5` exactly (not 0.49999…). |
| UC5 | Expression → graph | Type `x² − 2` → the preview shows "Function of x" with a mini graph → tap on "Graph" → graph view with `f(x) = x² − 2`, zeros marked. |
| UC6 | Define and use a function | `f(x) ≔ 3x² + 1` → later `f(2)` → `= 13`. |
| UC7 | Store a variable | Long-press the result → "Save as variable" → `a`. Then `a × 2`. |
| UC8 | Several graphs, intersection | Create a second function `g(x) = 2x` in the graph → intersections appear as points → a tap shows the coordinates. |
| UC9 | Table of values | Function → "Table" → adjust x start/step → scroll. |
| UC10 | Edit an old calculation | Tap the expression in the history → it is loaded into the input → change → `=`. |

---

## 3. Core principles of the UX

1. **Expression before mode.** There is no "graph mode", "statistics mode" or "equation mode". What an expression is follows from its content (number, function of `x`, definition). The only global states are **DEG/RAD** and the **number system**. Both are visible in the top bar, the number system whenever it is not decimal.
2. **Immediate feedback.** Keys react on *press*, structures appear as you type, and an expression with `x` shows its graph at once. Incomplete input shows no red error while you type.
3. **One keypad for everything.** Calculating, defining functions in the graph, editing variables: the same keypad component with the same positions everywhere. Once learned, it can be used everywhere.
4. **Flat instead of nested.** A function is at most a page of the function deck and a key away; its second function takes one `SHIFT` tap or a long press more. There are no menus in menus.
5. **Everything is reusable.** Every result, every expression and every point in the graph can be inserted, copied, saved or plotted.
6. **Forgiving.** Destructive actions can be undone (editor undo, snackbar undo); undo replaces confirmation dialogs. The two exceptions cannot be undone and therefore ask first: "Reset all data" and discarding unsaved changes of a definition.
7. **Calm.** The `=` key is the one accent surface of a screen. Other fills only mark a state that is switched on (armed SHIFT, a number system other than decimal). Animations explain state changes and do not decorate.
8. **Make exactness visible.** `=` precedes exact results, `≈` rounded ones. That shows whether a number can be trusted.

---

## 4. Information architecture and navigation

### 4.1 Structure

```
App
├── Calculator (primary area, start screen)
│   ├── History (a sheet; on the phone in landscape beside the keypad)
│   ├── Input row + hint (definition, function card)
│   └── Keypad (toolbar · function deck · main field)
├── Graph (primary area)
│   ├── Canvas
│   └── Function list (bottom sheet, uses the same keypad)
├── Library (sheet, reachable from everywhere)
│   ├── Functions
│   └── Variables
├── Table (sheet/overlay, opened from a function)
└── Settings (full-screen sheet, from the top bar and the library header)
```

### 4.2 Navigation: decision

**Variants compared:**

| Variant | Pro | Contra |
|---------|-----|--------|
| A: Bottom tab bar | familiar, close to the thumb | costs ~56 dp of height that the keypad lacks; feels like a generic app |
| B: Horizontal swipe between areas | fast | collides with deck paging, cursor drag and graph pan |
| C: **Segmented control in the top bar** + contextual transitions | saves space, calm, no gesture conflicts | at the top, so harder to reach with the thumb |

**Decision: C.** The most frequent switch, calculator → graph, goes through **contextual actions in the thumb area** ("Graph ▸" on a function card). The segmented control is the explicit, rarer way.

### 4.3 Top bar (52 dp, identical in both areas)

```
[ DEG ][ HEX ]   [  Calculator │ Graph  ]      [ ƒ ][ ⚙ ]
 left: angle mode, number system   center: segment   right: library, settings
```

- **DEG/RAD chip**: a tap toggles (haptics light). The chip shows the current mode as text. On a switch the function card and the graphs are recomputed immediately.
- **Number system chip** (`HEX`/`OCT`/`BIN`): only outside decimal; a tap switches back to decimal (6.3).
- **Segment**: switch with a 200 ms crossfade + 12 dp slide in the direction of the switch. Both areas stay in memory (`IndexedStack`); state and scroll position are kept.
- **ƒ button**: opens the library as a sheet (detent 90 %).
- **Gear directly to the right of ƒ**: opens the settings with one tap, on calculator and graph as well as in landscape and on large displays. The additional access in the library header stays available.

### 4.4 Transitions between areas

| From → to | Trigger | Behavior |
|-----------|---------|----------|
| Calculator → graph | "Graph ▸" on a function card | The function is defined (next free name) and made visible, the area switches, the viewport adapts (*auto-fit*), the mini graph morphs into the canvas (hero, 320 ms) |
| Calculator → table | "Table" on a function card | The table sheet opens over the calculator |
| Graph → calculator | Point card → "Insert into calculation" | Switch to the calculator, a value chip is inserted at the cursor |
| Graph → table | Function row → menu "Table" | Table sheet with all visible functions as columns |
| Library → calculator | Tap on a variable/function | The sheet closes, `a` or `f(□)` is inserted at the cursor |

---

## 5. Screens

All dimensions refer to a reference device of 390 × 844 dp (portrait).

### 5.1 Calculator (main screen)

```
┌──────────────────────────────────────────┐
│ DEG        [ Calculator │ Graph ]    ƒ ⚙ │ Top bar 52dp
├──────────────────────────────────────────┤
│             Show history ▴               │ History button (opens the sheet)
│                                          │
│                                          │
│                                          │
│                       sin(30°) + 2▏      │ Calculation (32pt)
│                                          │ Result line: only after =
│                                          │ Fixed space for HEX/OCT/BIN
├──────────────────────────────────────────┤
│ SHIFT ◀ ▶     Basic  Bases  More      ↶  │ Toolbar 44dp (SHIFT fixed)
│ a b/c ⁿ√x x³   10ˣ  logₙ  eˣ             │ (gold: second function)
│ □/□  √x   x²   xⁿ   log   ln             │ Function deck
│ ≔    °    %    sin⁻¹ cos⁻¹ tan⁻¹         │ (Basic 3×6 like a school
│ x    y    x⁻¹  sin   cos   tan           │ calculator; Bases/
│ RCL MATH  |x|  ±     ENG   e             │ More 2×6, paginated)
│ STO CONST (    )     S⇔D   π             │
│ 7     8     9     ⌫     AC               │ Main field 4×5
│ 4     5     6     ×     ÷                │
│ 1     2     3     +     −                │
│ 0     .    ×10ⁿ   Ans   =                │
└──────────────────────────────────────────┘
```

**History**
- The history opens as a **sheet** from the bottom (90 % of the height, like the library): a narrow row "Show history ▴" in `text2` (contrast ≥ 4.5:1) above the input opens it, `✕`, dragging it down or a tap beside it closes it. The keypad behind it stays as it is. The newest entry is at the top; scrolling down goes back in time.
- The sheet lists every entry, including the calculation that is on display behind it. Loading an entry into the input and "Graph ▸" close the sheet, because both happen behind it; toggling a result, the table and "Save as variable" leave it open.
- **Phone in landscape:** there the history is not a sheet. The row shows and hides it ("Show history ▴"/"Hide history ▾") in the column beside the keypad, above the input, with the newest entry at the bottom next to the input; the calculation on display is not repeated in it.
- As on a school calculator, the **current calculation** (expression + result, the same presentation and gestures as in the history) stays in the display after `=`, independent of the history. It is not a history entry: **AC** discards it (the entry stays in the history and only appears there now), new input replaces it (operators continue with `ans`), **⌫/◀/▶** bring the expression back for editing, **STO** stores its result. Expression (`currentExpr`, 32 pt, secondary) and result (`currentResult`, 32 pt, primary) are on separate, right-aligned lines. The result line stays empty during input; it is only filled with `=`. The space of both lines stays reserved, and no additional input row appears after `=`. Long expressions scroll horizontally, long results are shrunk within their area.
- Entry = expression (left, 17 pt, secondary) + result (right, 24 pt, primary, with `=`/`≈`).
- **Function entries** (the expression contains a free `x`) show, instead of a result: "Function of x", a mini graph (64 × 32 dp) and the actions **Graph · Table**. If the function is already defined, a color dot in the function color is shown in front.
- **Definition entries** (`a ≔ 5`, `f(x) ≔ …`) show a small label "Variable" or "Function".
- Empty state (first launch): three subtle example rows in the tertiary color, e.g. `1/3 + 1/6`, `sin(30°)`, `x² − 2 → Graph`. A tap loads the example into the input. They show as long as the list is empty.

**Input row**
- Right-aligned, 32 pt, the result after `=` on its own line below. Long expressions scroll horizontally without shrinking the input font; the cursor stays visible. Other editors keep their previous automatic font fitting.
- Multi-line only through fraction height; there is no line wrapping.
- **No numeric live preview:** the result only appears after `=`; its line stays reserved while typing. Hints about definitions and function cards follow the input, and so do the three conversion rows of the number systems (6.3), whose space is reserved as well.
- For a definition the preview reads "Defines `a`" or "Defines `f(x)`"; for an expression with a free `x` the function card appears. It uses the reserved result/hint area (76 dp) directly below the calculation: a larger mini graph on the left, hint and easily reachable actions on the right. Before and after `=`, calculation, card and keypad stay in the same place.

**Keypad**: see chapter 6.

**The keypad is always visible**: it cannot be collapsed, and there is no handle between display and keypad.

### 5.2 Graph

```
┌──────────────────────────────────────────┐
│ RAD        [ Calculator │ Graph ]    ƒ ⚙ │
├──────────────────────────────────────────┤
│        │4                         [⌂] [⋯]│ ← floating controls
│        │                                 │
│ ╲      │2         ╱                      │
│   ╲    │        ╱                        │
│ ───●───┼──────●──────────── x            │ ● = zero (POI)
│ -4   ╲ │0   ╱ 2      4                   │
│        ╲__╱  ← extremum ○                │
│        │                                 │
│     ┌──────────────────┐                 │
│     │ Minimum          │                 │ ← point card (when selected)
│     │ (0 │ −2)  ⧉ ↗ ✎  │                 │
│     └──────────────────┘                 │
├──────────── ═══ ─────────────────────────┤ Function list (sheet)
│ ● f(x) = x² − 2                          │
│ ● g(x) = 2x                              │
│ ＋ Add function                           │
└──────────────────────────────────────────┘
```

- The **canvas** fills the whole area below the top bar; the sheet lies on top of it.
- The **function list sheet** has three detents:
  - *Peek* (88 dp): a horizontal row of chips with all functions (color dot + name). A tap on a chip shows or hides the function.
  - *Half*: a list with rendered expressions, as high as its content and at most half the height. For an empty list that is the hint and "Add function".
  - *Edit* (full keypad height): a tap on an expression or on "＋" opens it in the editor, and the keypad appears in the sheet. The canvas stays visible above it and updates live while typing.
- **Floating controls** at the top right (36 dp, surface fill):
  - `⌂` reset view (standard viewport, animated)
  - `⋯` popover: "Fit all functions", "Grid", "Axis labels", "Custom range…" (x/y min/max input)
- If a function is selected, the **point card** shows the POI or trace data (see chapter 8).

### 5.3 Library (sheet)

```
┌──────────────────────────────────────────┐
│ Library                             ⚙  ✕ │
│ [ Functions │ Variables ]                │
├──────────────────────────────────────────┤
│ ● f(x) = x² − 2                    👁  › │
│ ● g(x) = 2x                        👁  › │
│ ○ h(x) = sin(x)·eˣ                 👁  › │  (○ = hidden)
│                                          │
│ ＋ New function                           │
└──────────────────────────────────────────┘
```

- **Functions**: color dot, rendered definition, visibility toggle.
  - Tap → inserts `f(□)` into the calculator input, closes the sheet and shows the calculator.
  - `›` → detail view: edit the body (editor with keypad), delete. Color: [1.x].
  - Swipe left → delete with snackbar undo.
- **Variables**: name, value (formatted), time of the last change.
  - Tap → inserts the name into the calculator input, like a function.
  - `›` → edit the value (editor with keypad), delete.
- **Dependencies**: if a variable that a function uses is deleted, the function is kept and shows the error state "`a` is not defined" (see 6.8).

### 5.4 Table (sheet, 90 %)

```
┌──────────────────────────────────────────┐
│ Table of values                        ✕ │
│ Start [ −2 ]   Step [ 0.5 ]              │
├──────────┬─────────────┬─────────────────┤
│ x        │ ● f(x)      │ ● g(x)          │
├──────────┼─────────────┼─────────────────┤
│ −2       │ 2           │ −4              │
│ −1.5     │ 0.25        │ −3              │
│ −1       │ −1          │ −2              │
│ …        │ …           │ …               │
└──────────┴─────────────┴─────────────────┘
```

- Columns: `x` plus every selected function (calculator → one function; graph → all visible functions, at most 4 columns).
- **Start** and **Step** are inline fields edited with the Vertex keypad (variant "numeric", see 6.6). Defaults:
  - Opened from the graph: start = left viewport edge rounded to a "nice" value; step = grid spacing.
  - Opened from the calculator: start 0, step 1.
- The rows are created lazily; you can scroll down without limit. At the top is "↑ Earlier values": a tap moves the start back by 20 steps.
- Undefined values appear as `—` (tertiary color), not as an error.
- Formatting: 8 significant digits, tabular figures, right-aligned.
- Tap on a row: if the table was opened from the graph, the sheet closes and the trace jumps to this `x`. Otherwise the value is copied (toast "Copied").

### 5.5 Settings

A simple list without subpages except "About":

| Group | Setting | Values (default in **bold**) |
|-------|---------|------------------------------|
| Appearance | Appearance | System, Light, Dark; chosen on the first launch |
| Numbers | Format | **Auto**, Fix (n), Sci (n), Eng (n); n = 0…12, default 6 |
| | Decimal separator | **System**, Comma, Point |
| | Digit grouping | **on** (thin space) / off |
| | Prefer fractions | **off** / on |
| Calculation | Angle mode on launch | **Last used**, DEG, RAD |
| Interaction | Haptic feedback | **on** / off |
| Data | Clear history | Action with snackbar undo |
| | Reset all data | Action with confirmation |
| Info | About Vertex | Version, privacy, licenses |

**First launch:** before the app opens, a page asks for the appearance: "System default", "Light" or "Dark". Nothing is selected for the user. A tap applies the option at once, so the page shows what it looks like; "Continue" confirms and is only available once an option is selected. The page comes back until the choice is confirmed and never after that; "Reset all data" sets the appearance to "System" without asking.

### 5.6 Landscape (phone)

```
┌──────────────────────────────────────────────────────────────────────────┐
│ DEG                  [ Calculator │ Graph ]                         ƒ  ⚙ │
├───────────────────────────────┬──────────────────────────────────────────┤
│        Show history ▴         │ SHIFT ◀ ▶         Bases   More         ↶ │
│                               │ □/□   √x    x²    xⁿ    log   ln         │
│                               │ x     y     x⁻¹   sin   cos   tan        │
│                  sin(30°)+2▏  │ STO   CONST (     )     S⇔D   π          │
│                        = 2.5  │ HEX   DEC   OCT   BIN                    │
│                               │ A     B     C     D     E     F          │
│                               │ 7     8     9     ⌫     AC               │
│                               │ 4     5     6     ×     ÷                │
│                               │ 1     2     3     +     −                │
│                               │ 0     .    ×10ⁿ   Ans   =                │
└───────────────────────────────┴──────────────────────────────────────────┘
   40 %                            toolbar · deck 5×6 (Basic + Bases) · main field 4×5
```

- **Calculator**: display on the left with 40 % of the width, the extended deck (5×6) on the right: "Basic" always at the top (3 rows, with SHIFT second functions), below it the page selected by tab: "Bases" (default) or "More" replace the two bottom deck rows. Toolbar, deck and main field are stacked; deck and main field share the height 5 : 4, so all rows are equally high. The top bar spans the full width. The history is hidden at first; "Show history ▴" shows it above the input (5.1).
- **Graph**: the canvas takes the full area, the function list becomes a right sidebar (320 dp) that contains the keypad while editing.

On iOS the iPhone is locked to portrait in 1.0; the landscape layout applies to Android phones and to wide but flat windows.

### 5.7 Tablet

Breakpoints (logical width):

| Class | Width | Layout |
|-------|-------|--------|
| Compact | < 600 dp | Phone layout (above) |
| Medium | 600–839 dp | Phone layout, keypad max. 560 dp wide and centered; history sheet across the full width |
| Expanded | ≥ 840 dp and ≥ 720 dp height | **Two columns:** calculator on the left (display + keypad, 480 dp; the history is a sheet), graph permanently visible on the right. The segmented control is dropped. The library becomes a sidebar (320 dp) over the right edge of the graph (collapsible). |

Width alone does not decide: many phones are wider than 840 dp in landscape but only around 400 dp high. Areas from 840 dp width and below 720 dp height (phone in landscape, small tablet, foldable) use the landscape layout from 5.6. Narrower areas use it when they are wider than high and lower than 600 dp; a taller landscape area (split screen) keeps the phone layout.

In the expanded layout the keypad gets the landscape deck (5×6). When an editor with its own keypad is open next to it (function editor of the graph, definition editor in the library sidebar), both keypads are visible, and each types into its own editor. Every input with a free `x` appears there **immediately as a dashed preview curve** in the graph. Only "Graph ▸" makes it permanent. That is the strongest expression of the core promise and only makes sense on large displays.

**Hardware keyboard** (tablet, Android desktop): see 6.7.

---

## 6. Operating concept of the calculator

### 6.1 Structure of the keypad

The keypad consists of three zones, from top to bottom:

1. **Toolbar** (44 dp): `SHIFT` · cursor `◀ ▶` · deck tabs `Basic Bases More` (width by label length, one shared font size) · undo `↶` (long press `↶` = redo). `SHIFT` sits here instead of in the deck so it stays visible on every page (outlined in gold like the second functions, armed with a gold fill). In landscape only the tabs `Bases More` ("Basic" is always visible). The numeric variant has no deck and therefore no `SHIFT`.
2. **Function deck** (key height 0.75 u, paginated horizontally): mathematical functions. Visually restrained: smaller keys on a quieter surface (`deckKey`). The start page "Basic" has 3 rows × 6 columns in the arrangement of the function rows of a school calculator; the pages "Bases" (the number systems) and "More" have 2 × 6 each. The deck area is always three rows high; two-row pages sit at the top, the third row stays free. So nothing shifts when the page changes.
3. **Main field** (4 × 5, key height u, see 9.4): the lower block of the school calculator: digits, `⌫`/`AC`, basic arithmetic, `×10ⁿ`, `Ans`, commit.

**Why the arrangement follows the school calculator:** students know the key positions of their school calculator by heart. The structure templates (fraction, root, square, power) are therefore in the first function row of the start page as they are there, not in the main field. They are reachable without paging, and `÷`/linear input stays the exception.

### 6.2 Main field (fixed, identical in all contexts)

| | Column 1 | Column 2 | Column 3 | Column 4 | Column 5 |
|---|---|---|---|---|---|
| R1 | `7` | `8` | `9` | `⌫` | `AC` |
| R2 | `4` | `5` | `6` | `×` | `÷` |
| R3 | `1` | `2` | `3` | `+` | `−` |
| R4 | `0` | `,` / `.` | `×10ⁿ` | `Ans` | `=` commit |

- Exactly the lower key block of a common school calculator; `⌫` corresponds to `DEL`.
- `,`/`.` shows the active decimal separator.
- `Ans` inserts the last result (`ans`); disabled in the numeric variant.
- `x` is on the Basic page.
- `=` is the only accent surface.

### 6.3 Function deck: pages

**Basic** (start page, 3×6): the function rows of a school calculator, everything important without paging. The second function (`SHIFT`) is in square brackets.
| □/□ [□ □/□] | √x [ⁿ√x] | x² [x³] | xⁿ [10ˣ] | log [logₙ(x)] | ln [eˣ] |
|---|---|---|---|---|---|
| ***x* [≔]** | ***y* [°]** | **x⁻¹ [%]** | **sin [sin⁻¹]** | **cos [cos⁻¹]** | **tan [tan⁻¹]** |
| **STO [RCL]** | **CONST [MATH]** | **( [\|x\|]** | **) [±]** | **S⇔D [ENG]** | **π [e]** |

- **Every key on Basic and More has a second function**: inverse (`ln`/`eˣ`, `sin`/`sin⁻¹`), generalization (`√x`/`ⁿ√x`, `log`/`logₙ(x)`, `x²`/`x³`), counterpart (`STO`/`RCL`, `π`/`e`, `(`/`|x|`, `x`/`≔`, `n!`/`rand`, physical/mathematical constants) or an additional calculation aid (`±`, `ENG`).
- **SHIFT** (toolbar, one-shot as on a school calculator): a tap arms it. Only the SHIFT key itself gets a full golden surface (`keyShift`) with contrasting text; the other keys keep their surface. On every key with a second function the two labels swap sizes: the second function, golden and of the same weight as before, grows to main label size, and the main function below it shrinks. Text labels and painted math labels behave alike. Label positions and key dimensions stay the same. The next key with a second function triggers it, any other key its main function; afterwards SHIFT is released. A deck tab changes the page and leaves SHIFT armed. Another tap on SHIFT releases it without effect.
- Second functions are printed small in gold (`keyShift`, ≥ 4.5:1 on the deck surface) above the main label, like the print above the keys of a school calculator. **Holding** (500 ms) such a key triggers the second function directly. Screen readers read "sine, shift: arcsine"; the second function is also reachable as a long-press action.
- `S⇔D` toggles the displayed calculation (after `=`) between fraction and decimal, like a tap on the result. `SHIFT + S⇔D` (`ENG`) switches engineering notation with powers of a thousand on for this result, or back to standard (`14500 ↔ 14.5×10³`). Value and general format settings are kept. A normal `S⇔D` also leaves ENG. `SHIFT` + fraction key inserts the mixed fraction template with whole, numerator and denominator slots; an integer directly left of the cursor becomes the whole part.
- `SHIFT` + `y`: degree sign as a postfix; `30°` is 30 degrees in RAD mode too.
- `STO` opens the letter picker in store mode (tapping a letter confirms immediately): creates `name ≔ input` and commits. Classic STO without a detour through the history.
- `RCL` (`SHIFT` + `STO`) opens the letter picker in insert mode: a tap inserts the variable and closes the picker. **AC** closes both STO and RCL without clearing the calculation. Only another AC clears the calculation.
- `CONST` opens the physical constants sheet (6.9). `SHIFT + CONST` (`MATH`) opens mathematical constants: π, e, τ, φ, √2, √3, ln(2) and ln(10). They are inserted as editable expressions instead of rounded decimal values.
- `SHIFT + )` (`±`) changes the sign of the operand at the cursor. In an empty input it starts a negative number; after `=` it continues with `Ans`. The new result appears as usual only after another `=`.

**Bases** (2×6): the number systems.
| HEX | DEC | OCT | BIN | | |
|---|---|---|---|---|---|
| **A** | **B** | **C** | **D** | **E** | **F** |

- `HEX`/`DEC`/`OCT`/`BIN` select the **number system** for input and display (10.5), which is not an undo step; the key of the selected system has a signal color background. No second functions.
- In HEX/OCT/BIN the digits type a base literal: at the start of a number the keypad adds the prefix (`0x`, `0o`, `0b`) itself, further digits are appended (one undo step per key). Digits outside the system, the separator and `×10ⁿ` are disabled. The expression stays unambiguous: the prefix is part of the expression (muted, digits upright and large: `0xFF`), and a system change does not alter what has already been typed.
- `A`–`F` are only active in HEX (otherwise they would be variables or Euler's `e`). ⌫ after the only digit of a literal deletes the prefix as well.
- The number system **is kept when the page changes**; this way all functions (`mod`, `div`, parentheses) are available in HEX. It is not stored: every launch starts in decimal. Outside DEC, a chip `HEX`/`OCT`/`BIN` next to `DEG` in the top bar shows the system; a tap switches back to decimal.
- **Conversion**: if the page is open or a system other than DEC is selected, the display shows the current value (the input, even a single number, otherwise the displayed result) below the input in the three other systems (BIN in groups of four, OCT in groups of three). A tap on a row selects the system, a long press copies the value.

**More** (2×6): rarer functions, every key a pair.
| nCr [nPr] | gcd [lcm] | mod [div] | floor [ceil] | min [max] | n! [rand] |
|---|---|---|---|---|---|
| **sinh [sinh⁻¹]** | **cosh [cosh⁻¹]** | **tanh [tanh⁻¹]** | **f(x) [f(x)≔]** | **g(x) [g(x)≔]** | **h(x) [h(x)≔]** |

- `div`: integer quotient `⌊a/b⌋`, matching `mod` (`a = b·div(a,b) + mod(a,b)`).
- `f(x)`, `g(x)`, `h(x)`: the function call `f(□)` if defined, otherwise a definition starts (`f(x) ≔ `). `SHIFT` + key redefines the function: the head `f(x) ≔` goes in front of the input, the previous input becomes the body.
- Variables and functions are managed in the library `ƒ`; there is no longer a separate function picker.
- `round` remains reachable by typing its name (no key).

**Deck behavior**
- Switch by horizontal swipe on the deck or by tapping the tab in the toolbar. The active tab is underlined (2 dp, primary text color).
- The page stays while the app runs; after a commit the deck does **not** jump back automatically. It is not stored: every launch starts on "Basic".
- The key labels are rendered with the math engine itself (chapter 7), so `x²`, `ⁿ√x` and `logₙ(x)` match the expression exactly in typography. A template names its operand `x` and a second parameter `n` (`xⁿ`, `ⁿ√x`, `logₙ(x)`, `×10ⁿ`); only the two fraction templates show empty slots, because they have no operand to name.

### 6.4 Key behavior

| Key | Behavior |
|-----|----------|
| Digits, operators | **Fire on pointer down** (main field). Several fingers at once are allowed: every key processes its own pointer, fast typing with two thumbs works. |
| Deck keys | Fire on **tap up** because the deck can be swiped horizontally. Canceled if the finger moves > 12 dp. Keys with a second function: holding ≥ 500 ms triggers the second function. |
| `SHIFT` | One-shot modifier (6.3): next key with a second function → second function, otherwise main function; then released. The hardware keyboard is unaffected. |
| `⌫` | Deletes according to the rules in 7.5. **Holding**: after 400 ms repeat at 12/s, after 1.5 s at 24/s. With an empty input it brings the calculation on display back into the input (5.1). |
| `AC` | Clears the input (undoable). With an empty input it discards the calculation on display (5.1), otherwise it has no effect. **Never** clears the history. |
| `=` | Commit (6.5). |
| `◀ ▶` | Cursor navigation (7.4). Holding = repeat. With an empty input they bring the calculation on display back into the input (5.1). |
| `(` | Creates a parenthesis with auto-closing (ghost parenthesis, 7.3). |
| `)` | If the cursor is inside a parenthesis or the argument of a function: it jumps behind the closing parenthesis. Otherwise: no effect and haptics "rejected". |
| Operator as the first input directly after a commit | Inserts `ans` in front (`+ 3` → `ans + 3`). Applies to `+ × ÷ xⁿ x² x³ % ! x⁻¹` after the commit of a calculation, **not** to `−`: `−` starts a negative number. Exception: `−` directly after the commit **and** within 1.5 s → `ans −` (classic chain calculation). |
| Decimal separator | A second separator in the same number is ignored (haptics "rejected"). A separator without a leading digit produces the display `0.`. |

### 6.5 Commit (`=`)

1. Empty input: no effect.
2. The input is parsed and evaluated (chapter 10).
3. **Error**: there is no commit. The error message appears below the input (error color, 15 pt), the input shakes (haptics "error"), and the cursor jumps to the error position if the engine provides one. The message disappears on the next input.
4. **Success**:
   - Calculation → history entry with a result snapshot.
   - Definition → the variable/function is created or overwritten, history entry of type definition. On overwrite a snackbar appears: "`a` updated (was 3)" · Undo.
   - Function of `x` without a name → history entry of type function (without a definition, without a graph) with the actions Graph/Table.
5. The input is cleared, `ans` is updated (calculations only).
6. Animation: see 9.9.

### 6.6 Keypad variants

There is one keypad component with three configurations:

| Variant | Use | Difference |
|---------|-----|------------|
| `full` | Calculator, function/variable editor | as described; in the function editor `=` means "done" (✓ glyph) |
| `numeric` | Table start/step, custom graph range, coordinates of a point | deck hidden; `Ans`, `× ÷ +`, `×10ⁿ`, the cursor keys and undo disabled; `=` → ✓ |
| `landscape` | Landscape, tablet expanded | deck 5×6 (Basic 3×6 fixed at the top, Bases/More 2×6 below by tab) |

Every keypad types into the editor of its host: the calculator input, the function or definition editor, or the fields of range, table and point (10.9).

### 6.7 Hardware keyboard [MVP, basic]

| Key | Action |
|-----|--------|
| `0-9 . ,` | digit/separator |
| `+ - * /` | `+ − × ÷`; `/` creates a **fraction** (smart fraction, 7.3) |
| `^` | power template |
| `( )` | parentheses |
| `!` `%` | postfix |
| Letters | Variables. Sequences of letters that form a function name (`sin`, `sqrt`, `ln`, `pi`, `ans` …) are converted into the function template or symbol automatically while typing. |
| `Enter`, `=` | commit |
| `Backspace`, `←`, `→` | like `⌫`, `◀`, `▶` |
| `Esc` | AC |
| `Home`, `End` | cursor to the start/end of the input |
| `Delete` | deletes to the right of the cursor, by the rules of `⌫` |
| `Cmd/Ctrl+Z`, `+Shift+Z` or `+Y` | undo/redo |
| `Cmd/Ctrl+C/V` | copy/paste the input (linear text form, see appendix A.3); with an empty input, copy takes the result on display |

In HEX the letters `a`–`f` type digits.

The keys go to the editor that was opened last and can be reached: the function editor of the graph, the definition editor of the library, the fields of a range, table or point sheet while their keypad shows, otherwise the calculator. Copy and paste do not apply to these numeric fields. An editor on the hidden page or under a sheet, menu or dialog gets nothing. While a sheet, menu or dialog is on top, `Esc` closes it instead of clearing. When an editor closes, the one before it has the keyboard again (10.9).

### 6.8 Variables and functions

**Allowed names [MVP]**
- Variables: one lowercase Latin letter, **except** `e` (constant), `x` (free variable), `t` and `i` (reserved for parameters and complex numbers). `y` is a normal storable calculation variable and sits directly to the right of `x`.
- Functions: one lowercase letter from the same pool. A name is **either** a variable **or** a function. A redefinition with the other type replaces the old definition (snackbar with undo).
- In the MVP functions have exactly one parameter, and it is called `x`.

**Creating**
1. Directly in the input: `a ≔ 5`, `f(x) ≔ x² − 2` (`≔` is on `SHIFT` + `x`).
2. From a result: long press → "Save as variable". The first free name from `a, b, c, d, k, m, n, …` is suggested. A small name picker (popover) saves immediately when a letter is tapped.
3. From a function card: "Graph ▸" creates the function under the next free name from `f, g, h, p, q, r, …`.
4. In the graph via "＋ Add function": without a name the next free one is assigned automatically. The presentation there is always `f(x) = …`.

A new function never takes a name that is in use. If all names are taken, "Graph", "＋ Add function" and "Duplicate" say so ("All names are in use. Delete a definition first.") and change nothing. The name picker of "Save as variable" then suggests no letter and says that picking one replaces it (with snackbar undo, as for every overwrite). The table of an expression without a name heads its column `y`.

**Semantics: decision**
- **Variables store a value snapshot.** `b ≔ a + 1` evaluates at the time of definition. Later changes to `a` do not change `b`. *Reason:* that matches the STO behavior of every pocket calculator and stays predictable. Live binding is planned for [1.x] with sliders.
- **Functions store their expression** and only resolve names at evaluation (late binding). So `f(x) ≔ a·x` reacts to changes to `a`, and the graph updates live.
- **Cycles** (`f(x) ≔ g(x)`, `g(x) ≔ f(x)`) are detected wherever a function is written (commit, library detail, graph editor) and rejected: "Circular definition: f → g → f".
- **History entries are snapshots.** If a variable is changed later, old results in the history do not change.

### 6.9 Physical constants (`CONST`)

`CONST` opens a bottom sheet with symbol, name and value; a tap inserts the value as a chip into the input. Chips always show decimal; the calculation uses the exact value.

| Symbol | Name | Value |
|--------|------|-------|
| `c` | Speed of light | 299 792 458 m/s (exact) |
| `h` | Planck constant | 6.62607015×10⁻³⁴ J·s (exact) |
| `ℏ` | Reduced Planck constant | 1.054571817×10⁻³⁴ J·s |
| `G` | Gravitational constant | 6.67430×10⁻¹¹ m³/kg·s² (measured) |
| `e` | Elementary charge | 1.602176634×10⁻¹⁹ C (exact) |
| `Nₐ` | Avogadro constant | 6.02214076×10²³ 1/mol (exact) |
| `k` | Boltzmann constant | 1.380649×10⁻²³ J/K (exact) |

---

## 7. Mathematical input and display

### 7.1 Comparison of variants: input method

| Variant | Description | Assessment |
|---------|-------------|------------|
| A: System keyboard + linear text | type `1/(x+2)` | The system keyboard is unsuitable for math, covers half the screen, parenthesis chaos. ✗ |
| B: Custom keypad + linear text + pretty-print preview | linear input, a pretty rendering above it | Proven, but two representations at once; parentheses stay mandatory; the cursor sits in the "ugly" text. ◐ |
| C: **Custom keypad + structured WYSIWYG editor** | fractions, exponents and roots as real structures with slots; the cursor moves in the 2D rendering | The most natural rendering, no mandatory parentheses, more effort to build. ✓ |
| D: Handwriting | write the formula with finger/pen | Too imprecise and too slow on the phone; interesting on the iPad with a pen. [Vision] |

**Decision: C**, with **"smart linear" typing logic**: you type the way you would linearly, and the editor builds structures from it (e.g. `/` after `2x` makes the expression `2x` the numerator). This is known from Desmos and MathQuill, and it is the only method that is fast **and** naturally readable at the same time.

### 7.2 Structure elements of the editor

An expression is a **row** (`MathRow`), that is, a list of nodes. Some nodes contain rows themselves (**slots**).

| Node | Slots | Rendering | Input |
|------|-------|-----------|-------|
| `Char` | – | digit, `,`, operator `+ − × ÷`, letter | keys |
| `Symbol` | – | `π`, `e`, `ans`, `≔`, `°`, `%`, `!` | keys |
| `Fraction` | numerator, denominator | 2D fraction | `□/□` |
| `Sup` | exponent | superscript, binds to the preceding element | `xⁿ`, `x²`, `x⁻¹`, `eˣ`*, `10ˣ`* |
| `Root` | [index], radicand | root sign with vinculum | `√x`, `ⁿ√x` |
| `Paren` | content | scaling parentheses | `(` |
| `Abs` | content | scaling absolute value bars | `\|x\|` |
| `Func` | 1–n arguments, optional base | `sin(…)`, `log₂(…)`, `nCr(…, …)` | deck keys |
| `SciExp` | exponent | `×10` with a superscript slot | `×10ⁿ` |
| `ValueChip` | – | formatted value in a subtle capsule | point card, constants |

\* `eˣ` inserts `e` + `Sup`, `10ˣ` inserts `10` + `Sup`; the cursor is in the exponent in both cases.

**Empty slots** appear as **placeholders**: a rounded rectangle of 0.55 em × 0.75 em, a 1 dp dashed border in `keyPlaceholder`. If the cursor is inside, the border turns to the signal color.

### 7.3 Input rules (smart input)

**"Operand to the left of the cursor"** means in the following: the longest sequence of nodes to the left of the cursor in the current row up to the next operator `+ − × ÷ ≔`, the start of the row or the start of the slot. Examples: in `3 + 2x▏` the operand is `2x`, in `sin(x)²▏` it is `sin(x)²`.

| Action | Rule |
|--------|------|
| **Fraction** `□/□` | If there is an operand on the left: it is moved into the numerator, the cursor goes into the denominator. Otherwise: an empty fraction, cursor in the numerator. |
| **÷** | Always inserts the linear division operator, without a structure. |
| **Power** `xⁿ` | Inserts a `Sup` after the last **element** on the left (number, variable, symbol, structure) and puts the cursor into the exponent. If there is nothing or an operator on the left: first a placeholder base (empty `Paren`), then the `Sup`; the cursor is then in the base. |
| **x², x⁻¹** | Like power, but with a prefilled exponent. The cursor is **behind** the `Sup`, not inside it. |
| **Root** `√x` | Empty root, cursor in the radicand. Roots never enclose the left operand, because roots are read from left to right. |
| **ⁿ√x** | Cursor in the index first. |
| **Function** (`sin` …) | `Func` with an empty argument, cursor in the argument. The parentheses belong to the `Func` node and are not typed separately. A function with two arguments takes the operand on the left as its first: `10` + `nCr` → `nCr(10, ▏)`. |
| **`×10ⁿ`** | Needs a digit or the separator directly on the left; otherwise it is rejected. |
| **`(`** | Creates a `Paren`. **Everything to the right of the cursor up to the end of the row is not** enclosed; the parenthesis is empty and has a ghost closing parenthesis (`keyPlaceholder` until the content is no longer empty; secondary color afterwards). |
| **`)`** | Leaves the innermost `Paren` or function call. |
| **Letters** | Single variables. `ab` is `a·b`. |
| **Digits directly after `)` / a structure / a variable** | Allowed; interpreted as implicit multiplication (A.1). No `×` is inserted in the editor. |
| **Digit directly after a `ValueChip`** | Implicit multiplication; a space of 0.15 em is rendered between chip and digit. |

**Leaving the exponent:** with `▶` at the end of the slot. Operators (`+`, `−`) do **not** leave the exponent, otherwise `x^(n+1)` would be impossible. This rule is deliberately consistent and easy to learn. So that it is discovered: after the **first commit** of an expression with an exponent a one-time tip appears: "Use ▶ to leave the exponent."

### 7.4 Cursor and navigation

- The cursor is a **position in a row**: `(path to the row, index 0…n)`.
- **`▶` traversal** (reading order):
  - before a structure → start of the first slot
  - end of a slot → start of the next slot of the same structure
  - end of the last slot → behind the structure
  - `◀` is exactly the inverse
  - slot order: fraction = numerator, denominator; root = index, radicand; Func = base, arg1, arg2 …
- A **tap** on the input sets the cursor to the closest valid position (hit test in the layout tree, 7.7).
- **Cursor drag (trackpad gesture):** dragging horizontally on the input row moves the cursor step by step, one step per 14 dp, with haptics "selection" per step. While dragging, a magnifier (1.4×) appears above the cursor.
- The cursor only blinks after 500 ms of inactivity (period 1 s). During input it is steadily visible.

### 7.5 Deleting (`⌫`)

| Situation | Behavior |
|-----------|----------|
| A simple node to the left of the cursor | It is deleted. |
| A structure to the left of the cursor | The cursor **enters** the structure at the end of its last slot; nothing is deleted. |
| Cursor at the start of a slot that is not the first | The cursor jumps to the end of the previous slot. |
| Cursor at the start of the first slot, all other slots empty | The structure is **dissolved**: the content of the first slot is moved into the parent row, the structure disappears. For `Sup`: the exponent is dissolved; if it is empty, the `Sup` is deleted. |
| Cursor at the start of the first slot, other slots not empty | The structure is **marked** (signal color 16 % fill). The next `⌫` deletes it completely, any other input clears the mark. |
| `Func` with an empty argument, cursor in the argument | Deletes the whole `Func`. |

### 7.6 Display (rendering rules)

**Typography** (font see 9.3; all sizes relative to the base size *em* of the row):

| Element | Rule |
|---------|------|
| Digits | tabular figures (`tnum`), upright |
| Variables (`a`–`z`, `x`) | *italic* |
| Function names (`sin`, `log`) | upright, 0.95 em, secondary color 90 % |
| Constants `π`, `e` | upright (deliberate deviation from the LaTeX convention: recognizable as constants instead of variables) |
| Operators | real glyphs `+ − × ÷` (U+2212 minus), space 0.22 em on both sides; unary minus without space |
| Implicit multiplication | no symbol, space 0.06 em |
| Fraction | numerator/denominator centered, fraction bar 0.06 em thick, 0.15 em overhang, math axis at 0.28 em above the baseline. **Scaling:** fractions at level 1 stay at 100 %, nested ones at 80 %, minimum 60 %. |
| Exponent | 70 % of the base size, baseline raised by 0.45 em; minimum 55 % |
| Root | painted path (hook + vinculum), stroke width 0.06 em; index 55 % |
| Parentheses / absolute value | font glyphs for a content height ≤ 1.2 em; above that painted paths that scale with the height |
| `ValueChip` | capsule: background surface-2, radius 0.25 em, padding 0.15 em, content 90 %; the value in the number format of the settings (10.5) |
| Ghost parenthesis | `keyPlaceholder` |
| Placeholder | see 7.2 |

**Results** are rendered with the same layout: fractions as a 2D fraction, `×10ⁿ` with a real exponent. An `E` **never** appears in the UI.

### 7.7 Render engine: decision

| Variant | Assessment |
|---------|------------|
| `flutter_math_fork` (KaTeX port) | Good static rendering, but no editing and no cursor geometry. The layout cannot be influenced, and there is a maintenance risk. Unusable for the editor. ✗ |
| WebView + MathJax/MathLive | Latency, foreign-body UX, memory. ✗ |
| **Custom layout engine** | Full control over cursor, hit test, animation and style; one renderer for editor, history, keys and table. Effort about 2–3 weeks. ✓ |

**Decision: a custom, lean box layout engine** (`math_render`):
- `layout(MathRow, MathStyle) → LayoutBox`: a tree of boxes with `width`, `ascent`, `descent` and child offsets. Every box knows its editor path.
- Text via `TextPainter` with a cache per (glyph string, size, style).
- `paint(Canvas, LayoutBox)` paints glyphs and paths.
- `caretRect(LayoutBox, Cursor) → Rect` and `hitTest(LayoutBox, Offset) → Cursor`.
- Only **one** font family is bundled so that the metrics are identical on iOS and Android.

---

## 8. Graphing UX

### 8.1 Feature set [MVP]

- Functions of the form `y = f(x)`, up to **10 visible** functions at once.
- Pan, pinch zoom, double-tap zoom, inertia.
- Trace with snapping.
- POIs: **zeros, local extrema, intersections** (between visible functions), **y-intercept**.
- Correct rendering of gaps in the domain (poles, roots with a domain boundary, jumps).
- Axes, grid with adaptive "nice" steps, labels.
- Live update while editing a function and on variable changes.

### 8.2 Viewport and gestures

| Gesture | Effect |
|---------|--------|
| Drag with 1 finger (on empty space) | Pan, with inertia (friction 0.0015/ms, fling from 300 dp/s) |
| Pinch | Zoom around the focal point. **Axis lock:** if the finger distance at the start of the pinch is mostly horizontal (angle < 20°), only x zooms; mostly vertical (> 70°), only y zooms; in between both axes zoom equally. |
| Double tap | Zoom ×2 around the tap point, animated over 220 ms |
| 2-finger tap | Zoom ×0.5 |
| Tap on a curve (tolerance 16 dp) | Selects the function: the curve is highlighted, its POIs appear, the trace starts at the tap point |
| Drag when the pointer down starts within 16 dp of a visible curve | **Trace** instead of pan; the curve is selected |
| Long press on a curve or a POI | Like tap, and the trace starts immediately with the magnifier |
| Tap on a POI | Shows the point card of the POI |
| Tap on empty space | Clear the selection |
| Mouse wheel, trackpad | The wheel zooms around the pointer; the trackpad pans and zooms |

- **Standard viewport:** x ∈ [−10, 10] across the width, y with the same scale (1:1), origin centered **in the visible range**: in portrait the function list sheet covers the lower part; the origin lies midway between the top edge of the canvas and the resting height of the sheet (half detent), not behind the sheet. Applies at launch, after `⌂` and after "Reset"; as long as no custom viewport is stored, the standard follows the resting height of the sheet (empty ↔ list). With RAD active and a trigonometric function the viewport stays the same; π axis labels come in [1.x].
- **DEG and trigonometric functions:** graphs evaluate in the global angle mode (principle "expression before mode", DEG/RAD is always visible). If a visible function uses `sin`, `cos` or `tan` in DEG mode (also through a called function), x ∈ [−360°, 360°] applies instead of [−10, 10] (y scale unchanged as for ±10), and the x axis uses degree steps (see 8.5). The same applies to auto-fit (search range ±360) and the mini graph of the function card.
- **Zoom limits:** units per pixel between 1e-12 and 1e12. At the limit there is haptic feedback (light) and a rubber-band effect.
- **Auto-fit** (after "Graph ▸" and "Fit all functions"): choose the x range so that all POIs found for the function(s) are visible with a 20 % margin, otherwise [−10, 10] (DEG + trigonometric function: [−360, 360]). The y range is determined by the 5th to 95th percentile of the samples in the x range plus a 15 % margin. If the range is too small (constant function), ±5 around the value is shown. The y range is fitted into the visible part above the sheet.

### 8.3 Trace and point card

- While tracing, a crosshair point (diameter 10 dp, function color, 2 dp ring in the background color) appears on the curve at `(x, f(x))`. A thin vertical guide line (hairline, tertiary color) runs to the x axis.
- **Snapping:** if the trace point is closer than 12 dp (in x direction) to a POI, it snaps, with haptics "selection". The card then shows the POI type as its title ("Zero", "Maximum", "Intersection with g").
- **Point card:** floats 16 dp above the point and avoids the edges. Content:
  - title (type or function name)
  - coordinates `(x │ y)` with 6 significant digits; in trace mode `x` rounded to a sensible pixel resolution
  - actions: `⧉` copy (the text "(x │ y)" with both values at full precision), `↗` "Insert into calculation" (inserts a **ValueChip** with the full x value and switches to the calculator; long press on `↗` → choice of x or y), `✎` "Enter coordinates"
- If the function value is undefined, the card shows "not defined at x = …" and only offers `✎`.
- **Entering coordinates:** `✎` opens the sheet "Point on f" with the fields `x` and `y` and the numeric keypad. One of them is entered, the other follows from the curve. A field starts with the value of the point; the first digit replaces it, and a change empties the other field. `✓` applies the active field:
  - `x`: the point moves to exactly this x. The card shows it as typed, neither rounded to a pixel nor snapped to a POI.
  - `y`: the point moves to the x nearest to it at which the function takes this value, searched in the visible range and, without a hit, in a range twenty times as wide. A value the curve only touches counts. If the curve does not reach the value, the sheet says so and stays open.
  - A point outside the visible range is brought into its middle; the zoom stays.

### 8.4 POI rendering

| POI | Glyph | Visibility |
|-----|-------|------------|
| Zero | filled circle 8 dp, function color | only when the function is selected |
| Extremum | ring 8 dp, function color | only when selected |
| Intersection | filled circle 8 dp, primary text color | only when one of the functions involved is selected |
| y-intercept | ring 8 dp, primary text color | only when selected |

Without a selection no POIs are visible, so the graph stays calm.

### 8.5 Axes and grid

- **Grid step:** the major step comes from {1, 2, 5} × 10ᵏ such that the on-screen spacing is between 72 and 160 dp (if no step fits, the one closest to 116 dp). The minor step is major step/5 (for factor 2: /4). Both axes are computed independently. For DEG + trigonometric function (8.2) the x axis instead takes degree steps from {15, 30, 45, 90, 180, 360, 720} (the same 72–160 dp rule; minor step /3, from 180° /4) and labels with "°"; on the phone (390 dp, ±360°) this gives 180° steps with 45° minor lines, from ≈ 640 dp width 90°.
- **Lines:** axes 1.25 dp in the primary text color at 70 %, major grid 1 dp "grid-major", minor grid 1 dp "grid-minor" (colors see 9.2). The minor grid is hidden when its spacing is < 14 dp.
- **Labels:** 12 pt, tabular figures, secondary color. They sit at the axes; if an axis lies outside the viewport, **the labels stick to the edge** (left or bottom) with a background plaque. The 0 is only labeled once, at the origin. Large and small numbers appear in scientific notation (`2×10⁶`).
- Grid and axes move exactly with the pan, without animating the steps. When the grid step changes, the new lines fade in over 120 ms.

### 8.6 Gaps in the domain (behavior)

| Case | Example | Rendering |
|------|---------|-----------|
| Pole | `1/x`, `tan(x)` | The curve ends on both sides, **no** vertical connecting line |
| Domain boundary | `√x`, `ln(x)` | The curve starts exactly at the boundary (bisection down to a quarter of a pixel) |
| Jump | `floor(x)`, `round(x)` | The curve is interrupted, no connecting line |
| Removable gap | `(x²−1)/(x−1)` at 1 | MVP: drawn through (sampling practically never hits x = 1). [1.x]: open circle via a symbolic check |
| Completely undefined in the range | `√(−1 − x²)` | No curve; the list entry shows the hint "Not defined in the visible range" |

### 8.7 Function list in the graph

- Every row: color dot (tap = visibility) · `f(x) = …` rendered · an error icon if the expression has an error (a tap shows the message).
- Long press on a row → menu: Edit, Table, Hide, Duplicate, Delete.
- The editor works live: every valid change is drawn immediately. For an invalid intermediate state the last valid curve stays at 40 % opacity.
- An expression **without** `x` (e.g. `3`) is a constant function and appears as a horizontal line.

---

## 9. Design system / visual direction

### 9.1 Design philosophy: "precision instrument"

- **Monochrome stage, colored mathematics.** The UI itself is neutral (graphite or paper). Color is only carried by functions (each has an identity color from input to curve), focus/cursor (signal color) and errors.
- **Typography carries hierarchy.** Differences come from size, weight and brightness, not from borders, shadows or color.
- **Surfaces instead of lines.** Keys stand out through their surface. Borders only exist as hairline dividers. Shadows are reserved for what floats: the function list sheet, popovers, the snackbar and the cursor magnifier.
- **No ornaments.** No gradients, no glassmorphism, no skeuomorphism, no Material ripple effects.
- **Geometry:** rounded rectangles in one radius system (9.5). This sets Vertex apart from the round iOS keys as well as from the Material pills.
- **Character element:** the Vertex "signal": cursor, active slot and focus use the same cool signal color. Where the cursor is, Vertex is "awake".

### 9.2 Colors (design tokens)

**Dark (default when the system is dark)**

| Token | Hex | Use |
|-------|-----|-----|
| `bg` | `#0E0F11` | App background, graph background |
| `surface1` | `#191B1F` | Sheets |
| `surface2` | `#22252A` | Chips |
| `surface3` | `#2D3137` | Popover |
| `keyDigit` | `#1C1E23` | Digit keys |
| `keyOp` | `#2E3238` | Operator and template keys (1.29:1 to `keyDigit`) |
| `keyPressed` | `#3A3F46` | Pressed state of the keys |
| `deckKey` | `#17191C` | Deck function keys (quiet tone) |
| `hairline` | `#2A2D33` | Dividers |
| `text1` | `#F1F2F4` | Primary text, results |
| `text2` | `#9AA0A9` | Expressions in the history, preview |
| `text3` | `#5D636C` | Hints, disabled labels, the example rows of the empty history |
| `keyPlaceholder` | `#848A94` | Empty slots (`□`) and ghost parentheses, in formulas and key labels (≥ 3:1 on `bg` and all key surfaces) |
| `handle` | `#6C727B` | Drag handles of sheets |
| `keyShift` | `#D9A93E` | Second-function labels (SHIFT), gold like the print on a school calculator (≥ 4.5:1 on `deckKey`) |
| `signal` | `#8B9BFF` | Cursor, active slot, focus, selection (16 % fill) |
| `commit` | `#F1F2F4` | `=` key (surface) |
| `onCommit` | `#0E0F11` | `=` glyph |
| `error` | `#FF6B6B` | Error messages |
| `gridMajor` | `#23262B` | Grid |
| `gridMinor` | `#17191C` | Fine grid |

**Light**

| Token | Hex |
|-------|-----|
| `bg` | `#F5F5F3` |
| `surface1` | `#FFFFFF` |
| `surface2` | `#EAEAE7` |
| `surface3` | `#DCDCD8` |
| `keyDigit` | `#FFFFFF` |
| `keyOp` | `#E3E3DF` |
| `keyPressed` | `#D6D6D1` |
| `deckKey` | `#EDEDEA` |
| `hairline` | `#DEDED9` |
| `text1` | `#111214` |
| `text2` | `#5C6069` |
| `text3` | `#A3A7AE` |
| `keyPlaceholder` | `#777C84` |
| `handle` | `#80858D` |
| `keyShift` | `#8A5A00` |
| `signal` | `#3D4FE0` |
| `commit` | `#111214` |
| `onCommit` | `#F5F5F3` |
| `error` | `#CE3030` |
| `gridMajor` | `#E2E2DE` |
| `gridMinor` | `#EDEDEA` |

**Decision on the `=` key:** it is an inverted surface (light on dark, dark on light) and **not** colored. That looks calmer than a colored accent, is distinctive (iOS uses orange, Material a tonal color) and leaves color entirely to the functions.

**Function palette** (order of automatic assignment, cyclic):

| # | Name | Dark | Light |
|---|------|------|-------|
| 1 | Coral | `#FF7A5C` | `#D9472B` |
| 2 | Sky | `#4FB0FF` | `#1F74D6` |
| 3 | Mint | `#45D6A0` | `#0E9466` |
| 4 | Amber | `#FFC24D` | `#B57A00` |
| 5 | Orchid | `#D08CFF` | `#9145D6` |
| 6 | Rose | `#FF7FBF` | `#C93A86` |
| 7 | Lime | `#9BE15D` | `#5C8A1F` |
| 8 | Cyan | `#43E0D8` | `#0E9E96` |
| 9 | Indigo | `#6E8FFF` | `#3D5BD6` |
| 10 | Magenta | `#E05CE0` | `#A83AA8` |

All pairings with `bg` have a contrast ≥ 3:1 (graphical elements, WCAG 1.4.11). The color is stored per function as a **palette index**, not as hex. That way the theme switch works without a migration.

### 9.3 Typography

**Decision: one family, *Inter* (variable, SIL OFL), bundled.**
*Reason:* excellent tabular figures, true italics for variables, many weights and identical metrics on both platforms (important for the math layout). The character of Vertex comes from layout, color and motion, not from an eccentric typeface.
OpenType features: `tnum` everywhere for numbers, `cv05` (closed `l`) in variables, `ss02` (slashed zero) **off**.

| Style | Size / line height | Weight | Use |
|-------|-------------------|--------|-----|
| `input` | 32 / 40 | 400 | Calculator input; other editors shrink down to 22 pt |
| `preview` | 20 / 26 | 400 | Existing secondary style; the calculator preview uses `currentResult` |
| `historyExpr` | 17 / 24 | 400 | History expression |
| `historyResult` | 24 / 30 | 400 | History result |
| `currentExpr` | 32 / 40 | 400 | Current calculation: expression |
| `currentResult` | 32 / 40 | 400 | Current calculation: result |
| `keyDigit` | 26 | 400 | Digits |
| `keyOperator` | 26 | 300 | `+ − × ÷ =` |
| `keyFunction` | 17 | 500 | Deck keys |
| `keyTool` | 15 | 500 | `AC`, `Ans` |
| `title` | 17 / 22 | 600 | Sheet titles |
| `body` | 15 / 20 | 400 | Lists, settings |
| `label` | 13 / 16 | 500 | Deck tabs, chips, labels |
| `caption` | 12 / 16 | 400 | Axis labels, timestamps |

For system text sizes (Dynamic Type / font scale): UI texts scale up to 1.3×, pages of scrollable text (settings, library list, privacy, licenses) up to 2.0×; key labels and input do **not** scale (the key size is fixed). For accessibility there is instead an option "Large keypad" in the settings [1.x].

### 9.4 Layout and spacing

- **Grid:** 4 dp. Common spacings: 4, 8, 12, 16, 24, 32.
- **Margins:** 16 dp for pages and lists, 12 dp beside the keypad.
- **Key gap:** 8 dp horizontally and vertically, in every layout.
- **Key dimensions from one unit u:** u is the main field key height = key width × 0.95, limited to 52–72 dp (reference device: ≈ 63 dp, almost square). Deck keys are 0.75 u high, the deck area always three rows. The keypad therefore has a fixed height, sits at the bottom and changes neither when the page changes nor through the display content. Surplus height goes to the display, never to the keys.
- **Display:** history button at the top, current calculation and input directly above the keypad; the space in between stays free. Calculations higher than their line (fractions, also in the numerator and denominator of a fraction) move nothing below them: they first take the room of the lines that are empty (the result line while typing, the conversion rows while they are hidden) and then 40 dp of headroom that the keypad leaves free above the display as long as u stays at least 52 dp. Only beyond that the display is scaled down; the keys always stay as they are. The keys only grow as far as the display keeps at least 240 dp (room for the current calculation and input), as long as u does not fall below 52 dp.
- **Small phones:** if the height is not enough for keys of 44 dp, the display is shrunk until it reaches its minimum size (see below).
- **Visible history (landscape):** the left column splits its height equally between history and current calculation; the keypad on the right stays fully usable.
- **Minimum size of the input zone:** display (history button + input) at least 180 dp; if the height is not enough, u shrinks. In the expanded layout the landscape deck fills the available keypad height with proportional rows.
- **History:** entries with 8 dp above and below; the expression on the left, the result on the right, at least 12 dp apart.

### 9.5 Key and component system

| Key type | Surface | Text | Radius |
|----------|---------|------|--------|
| Digit | `keyDigit` | `text1`, `keyDigit` | 14 dp |
| Operator `× ÷ + −`, `×10ⁿ`, `Ans` | `keyOp` | `text1`, `keyOperator` (`Ans`: `keyTool`) | 14 dp |
| `⌫`, `AC` | `keyDigit` | `text1`; `⌫` `keyOperator`, `AC` `keyTool` | 14 dp |
| Commit `=` | `commit` | `onCommit` | 14 dp |
| Deck key (functions, templates, `( ) x`) | `deckKey`; pressed `keyPressed` | `text1`, `keyFunction` | 10 dp |
| Toolbar key | transparent | `text1`; the active tab is underlined | 10 dp |
| Chip (DEG, function) | `surface2` | `label` | 8 dp |

- **Surface hierarchy:** digits (`keyDigit`) and operators (`keyOp`) differ in both themes by a luminance contrast of at least 1.25:1; deck keys (`deckKey`) sit quietly between `bg` and `keyOp`, so the tap area stays visible without competing with the digits.
- **Labels** never wrap (one line); if a label does not fit, it is shrunk. Function names (`sin`, `sin⁻¹`, `ln`, …) are always upright, only variables (`x`, `n`) italic. The empty slots of the fraction templates are drawn in `keyPlaceholder`. Second functions (SHIFT) are printed small in `keyShift` above the main label; an armed SHIFT fills the SHIFT key with `keyShift` and swaps the sizes of the two labels on the other keys (6.3).
- **Pressed:** the surface switches to `keyPressed` on pointer down (commit: 75 % opacity) and back on release, each over 80 ms. There is no scaling and no ripple.
- **Disabled:** text in `text3`, the surface stays.
- **Sheets:** modal sheets (history, library, table, range, point) have the `bg` surface, a top radius of 20 dp and a handle of 36 × 5 dp in `handle`, without shadow or border; the dimmed barrier sets them off. The function list sheet of the graph is not modal: `surface1`, a handle of 36 × 4 dp, a hairline at the top and a soft shadow. The constants sheets (6.9) are Material bottom sheets.
- **Snackbar:** `text1` surface with `bg` text (inverted), radius 12, at most one at a time, visible for 4 s (20 s while a screen reader or switch access is on), with an undo action. It floats 16 dp above the keypad that is in front and can be touched, so it never covers keys; without one, 16 dp above the bottom edge.
- **Icons:** outline, stroke width 1.5 dp, 20 dp size; painted by the app itself (`VxIcon`), without an icon font. Mathematical key labels are **never** implemented as icons but always rendered by the math engine.

### 9.6 Hierarchy in the calculator screen

1. Calculation at the top, confirmed result below (32 pt each; expression secondary, result primary)
2. Reserved area for three conversions (secondary)
3. Error and definition hints
4. History entries in the sheet (expression `text2`, result `text1` 24 pt)
5. Keypad (surfaces quieter than the text above)

### 9.7 Graph style

- Curves: stroke width 2.5 dp, selected 3.5 dp, round caps and joins. All curves stay opaque; the selected one is told apart by its width.
- Preview curve (tablet, 5.7): 2 dp, dashed 6/4.
- No anti-aliasing hack needed, Flutter/Impeller smooths paths.
- Background `bg`, no border around the canvas.

### 9.8 Dark/light mode

- The default is "System". The switch happens live without a restart.
- Both themes are worked out equally; the dark one is the "hero" theme for store screenshots.
- The status bar and the navigation bar (Android, edge to edge) are transparent; the app draws `bg` behind them.

### 9.9 Animations

Tokens: `fast` 90 ms, `base` 160 ms, `emphasized` 240 ms, `hero` 320 ms. Curves: `easeOutCubic` for appearing, `easeInOutCubic` for position changes. The function list sheet of the graph uses a spring (damping ratio 0.9, stiffness 420); modal sheets slide in over `emphasized`.

| Moment | Animation |
|--------|-----------|
| Key press | see 9.5 |
| Typing | Numeric results stay hidden while typing; the space of their line stays free |
| **Commit** | Normal calculations keep the expression in the same place without a flight or size change; the result appears on the reserved line below. Function entries stay in place the same way. Definitions fly from the input to their entry. |
| Error | Horizontal shake ±6 dp, 3 cycles, 260 ms damped; the error text slides in 4 dp from the top (`base`) |
| Inserting a structure | The new placeholder scales from 0.8 → 1 (`fast`) |
| Graph ▸ | The mini graph grows into the canvas (`hero`), the viewport animates (logarithmic interpolation of the scale) |
| Double-tap zoom | 220 ms, logarithmic scale interpolation |
| POIs appear | Scale 0 → 1, staggered by 20 ms per point, max. 200 ms in total |
| Deck page | Follows the finger 1:1, snaps with a spring |

**Reduced motion** (`MediaQuery.disableAnimations`): movements are replaced by `fast` crossfades, the shake is dropped (the error text stays), the hero is dropped.

### 9.10 Haptics

**Decision:** the package `haptic_feedback` (supports the semantic types `success`/`warning`/`error`/`selection`/`light`/`medium` on iOS and Android) with a fallback to `HapticFeedback` from `services` where the package cannot play a type.

| Event | Type |
|-------|------|
| Key pressed | `light`; number system keys and `S⇔D`: `selection` |
| Commit succeeded | `medium` |
| Commit error | `error` |
| Input rejected (second separator, `)` without an open parenthesis) | `warning` (subtle) |
| Cursor step while dragging, deck page snapped | `selection` |
| Trace snaps to a POI | `selection` |
| Zoom limit reached | `light` |
| DEG/RAD switch | `light` |
| Long-press menu opens | `medium` |
| Undo via snackbar | `light` |

**No** haptic feedback while scrolling, panning and for live updates. If haptics are switched off in the settings, they are disabled globally.

---

## 10. Technical architecture

### 10.1 Overview

```
┌──────────────────────────── Flutter app (vertex) ─────────────────────────────┐
│  app/ (shell, wires the features together)                                    │
│  features/  calculator/  graph/  library/  table/  settings/  shared/         │
│  keypad/    math_editor/ (editor view)    graph_render/ (painters, cache)     │
│  state/ (Riverpod providers and notifiers, editor, workspace rules)           │
│  data/ (JSON store, codecs, repositories)                                     │
│  math_render/ (layout, paint, hit test; knows no state)                       │
│  model/ (settings, history, viewport: plain values)                           │
│  design/ (tokens, theme, base widgets, device helpers)     l10n/ (texts)      │
│  (each folder imports only folders listed below it, see the app layers)       │
└───────────────────────────────────┬───────────────────────────────────────────┘
                                    │ imports (one way)
┌───────────────────────────────────▼───────────────────────────────────────────┐
│ packages/vertex_math  (pure Dart, NO Flutter import)                          │
│  foundation/ Result, errors with position, editor path, function reference    │
│  number/   Value (Rational | Real), arithmetic, formatting                    │
│  syntax/   builtin registry, linear lexer, tokens, Pratt parser, AST          │
│  editor/   MathRow tree, cursor, edit operations, JSON, linear text           │
│  eval/     environment, resolver, evaluator, builtin evaluation, compiler     │
│  workspace/ definitions, dependency graph, cycle check, input pipeline        │
│  analysis/ sampling, root/extremum/intersection search, auto-fit              │
│  (each folder imports only folders listed above it)                           │
└───────────────────────────────────────────────────────────────────────────────┘
```

**Core rule:** `vertex_math` is a pure Dart library, fully testable with `dart test` and without any dependency on Flutter or the app. Everything that is decided mathematically (including the editing logic!) lives there. The app only renders and forwards events.

*Why the editing logic lives in the math package:* it is pure tree transformation, most bugs arise exactly there, and this way it can be tested quickly and completely without widget tests.

**App layers.** The folders of `lib/` depend on each other in one direction only. `test/platform/layering_test.dart` reads every import and fails on a dependency that is not listed here, on a cycle and on a relative import that leaves `lib/`:

| Folder | May import |
|--------|------------|
| `main.dart` | `app`, `state`, `data` |
| `app` | `features/calculator`, `features/graph`, `features/library`, `features/settings`, `keypad`, `state`, `math_render`, `design`, `l10n` |
| `features/calculator` | `features/shared`, `keypad`, `math_editor`, `graph_render`, `state`, `math_render`, `design`, `l10n` |
| `features/graph` | the same, and `model` |
| `features/library` | `features/shared`, `keypad`, `math_editor`, `state`, `math_render`, `design`, `l10n` |
| `features/table` | `features/shared`, `keypad`, `graph_render`, `state`, `model`, `design`, `l10n` |
| `features/settings` | `state`, `design`, `l10n` |
| `features/shared` | `l10n` |
| `keypad`, `math_editor` | `state`, `math_render`, `design`, `l10n` |
| `graph_render` | `state`, `math_render`, `model`, `design` |
| `state` | `data`, `model`, `design` |
| `data` | `model` |
| `math_render` | `design` |
| `model`, `design`, `l10n` | nothing in the app |

Features import each other only where one opens the other: calculator → table, graph → table, library → settings. What several features need lives in `features/shared` (error texts, plain number text for fields, the key of the graph canvas). The value classes that are stored and passed around (`Settings`, `HistoryEntry`, `HistoryState`, `GraphViewport`) are in `model/`; `state/` exports the settings and history types together with their providers.

### 10.2 Pipeline

```
Key press ──► EditorOp ─► MathRow (+cursor)         [editor/]
                               │
                               ▼ linearize
                         TokenStream (structured tokens with child streams + path)
                               │
                               ▼ parse (Pratt)
                         Statement / Expr (AST)      [syntax/]
                               │
                               ▼ resolve(Environment)
                         ResolvedStatement: free variables {x}?,
                         dependencies                  [eval/]
                    ┌──────────┴───────────┐
                    ▼                      ▼
              evaluate() → Value     compile() → double Function(double x)
              (calculator, exact/real) (graph, table, analysis; fast)
                    │
                    ▼
              format(Value, FormatSettings) → FormattedNumber (structured)
```

- **Linearization instead of parsing the tree:** structure nodes become single tokens (`FractionTok(numTokens, denTokens)`, `SupTok(tokens)` …) whose children are parsed recursively. That way the parser sees a flat stream at every level and stays simple.
- **Every token carries its editor path.** Parse and evaluation errors therefore provide a cursor position.

### 10.3 Parser: decision

**Pratt parser** (top-down operator precedence), handwritten.
*Reason:* implicit multiplication, postfix operators and unary minus with correct binding are trivial in Pratt but cumbersome with parser generators. Error positions can be determined precisely, and no dependency is added.
Grammar, precedences and special rules: **appendix A**.

Besides the path from the editor there is a **linear text lexer** for paste, tests and the hardware keyboard. It produces the same token stream; a text→MathRow converter builds the editor tree from it (`fromLinear`). In the other direction `toLinear` produces text for copying. Linear text is untrusted input: text of more than 20 000 characters or 2000 tokens is rejected as `InputTooLong` before it is read, and text that nests deeper than a row can (127 slot levels, half the parser depth) as `RecursionTooDeep`.

### 10.4 Numbers: decision

| Variant | Assessment |
|---------|------------|
| only `double` | fast, but `0.1 + 0.2 = 0.30000000000000004` (only hidden by rounding), `1/3 + 1/6` not exact, no fraction display ✗ |
| arbitrary-precision decimal (`decimal` package) | exact for decimal fractions, no transcendentals, slow ◐ |
| **Hybrid: exact rational number (BigInt) + `double`** | exact as long as possible; fraction display for free; transcendentals fall back to `double` ✓ |

**Decision: hybrid.**

```dart
sealed class Value {}
final class RationalValue extends Value { final BigInt num; final BigInt den; } // reduced, den > 0
final class RealValue extends Value { final double v; }
// [1.x] ComplexValue, [1.x] ListValue, [1.x] MatrixValue
```

Rules:
- Number literals (including decimals and `×10ⁿ`) become `RationalValue` (`2.5` → 5/2).
- `+ − × ÷` on two rational numbers stay rational.
- `aⁿ` with rational `a` and integer `n` stays rational as long as the result fits the size limit below, whatever the size of `n` (`2^2000` and `(1/3)^1025` are exact; only a result beyond the limit falls back to `double`). If `n` is rational, it is checked whether the result is exact: `√(9/4) = 3/2`, `8^(1/3) = 2` via the integer root of numerator and denominator. Otherwise a `RealValue` is computed.
- `n!` for integers 0 ≤ n ≤ 1000 stays exact (BigInt).
- `abs`, `floor`, `ceil`, `round`, `mod`, `gcd`, `lcm`, `nCr`, `nPr`, `min`, `max` stay exact on rational numbers.
- Everything else (trigonometric functions, `ln`, `log`, `π`, `e` …) returns a `RealValue`. Exceptions with an exact result see below.
- **Size limit:** if a numerator or denominator has more than 4096 bits, the value switches to `RealValue` (protection against runtime explosion).
- Exact values may lie outside the `double` range (`1e400`, `1e-400`). Approximate powers and roots of such a base are not computed on its `double` (which is ∞ or 0) but through the BigInt logarithm, `exp(n · (ln numerator − ln denominator))`: `√(1e-401) ≈ 3.16e-201` and `(1e400)^(1/3) ≈ 2.15e133`, neither a silent 0 nor a false overflow. `ln` and `log` use the same logarithm.
- An approximate power of an exact base between 1/2 and 2 with an exponent of magnitude 16 or more takes the same route, `exp(n · ln a)` with `ln a` computed from the exact `a − 1`: `math.pow` works on the `double` of the base, whose rounding error is multiplied by the exponent. So `(1 + 1e-10)^(1e10) ≈ 2.71828182832` and `(1 + 1e-16)^(1e16) ≈ e`, although `1 + 1e-16` is the `double` 1. Smaller exponents and other bases use `math.pow`. The compiler applies the same rule to a constant base, computes a constant power once and takes a constant exponent exactly, so table and graph agree with the calculator.
- A `RealValue` with `NaN` or `±∞` produces an **error** (see 10.6) and is never displayed.

**Trigonometry precision**
- In DEG mode the argument is reduced exactly **before** the conversion: rational argument mod 360. For multiples of 30° and 45° a table provides exact values, rational where possible: `sin 30° = 1/2`, `cos 60° = 1/2`, `tan 45° = 1`, `sin 90° = 1`, `cos 90° = 0`. `tan 90°` → error "not defined". Values such as `sin 45° = √2/2` are marked as `RealValue` with `≈`.
- In RAD mode a `sin`/`cos`/`tan` result is snapped to 0 (exact) only when it is no larger than the rounding error of the argument can explain: |r| < 4 ulp of the argument `x` (at least 1e-15, at most 1e-9), and only for |x| ≥ 1. So `sin π = 0` and `sin(100π) = 0`, but a tiny argument keeps its tiny result (`sin 1e-16 ≈ 1e-16`, never 0). `tan` gives an error where `cos` is 0 by the same rule. The compiler applies the same snap, so table and graph agree with the calculator. The cosine of an exact 0 is exactly 1 in both modes.
- Inverse functions in DEG mode return degrees. The result is exact only for an exact argument with an exact angle: `asin` and `acos` of 0, ±1/2, ±1 and `atan` of 0, ±1 (`asin(1/2) = 30`, `acos(−1/2) = 120`, `atan(1) = 45`); in RAD mode only the angle 0 is exact (`asin 0`, `atan 0`, `acos 1`). Everything else is a `RealValue` with `≈`, however close it comes to a round angle (`atan(1e14) ≈ 90`). For an approximate argument, a result that differs from a non-zero integer by less than 1e-12 after the conversion is rounded to that integer, because the difference is rounding noise (`asin(√3/2) ≈ 60`, not 60.00000000000001); it stays an approximation. There is no rounding to 0: a tiny angle is the true result of a tiny argument (`atan 1e-14 ≈ 5.7e-13`). The compiler applies the same rounding.

### 10.5 Formatting

`Formatter.format(Value, FormatSettings, {DisplayOverride? override, maxSignificant = 12}) → FormattedNumber`:

```dart
class FormattedNumber {
  final bool negative;
  final String integerDigits;    // without grouping
  final String fractionDigits;   // without separator
  final int? exponent;           // null = no sci notation
  final bool isExact;            // controls "=" vs "≈"
  final (BigInt, BigInt)? fraction; // set when the fraction form is chosen
  final BigInt? mixedWhole;      // whole part of a mixed fraction
  final String? radixSuffix;     // "₁₆" … for another number system
}
```

The UI assembles separator, grouping (U+2009 thin space, only in the integer part, from 5 digits) and the `×10ⁿ` layout from it.

**Auto mode:**
1. `RationalValue`, integer and ≤ 15 digits → all digits, exact.
2. Prefer fractions = on **and** `RationalValue` with denominator ≠ 1 and denominator ≤ 10⁶ → fraction, exact.
3. `RationalValue` with a finite decimal representation (the denominator only has the prime factors 2 and 5) and ≤ 12 significant digits → exact.
4. Otherwise decimal with 12 significant digits, trailing zeros removed, `≈`.
5. Notation: plain if 1e-6 ≤ |v| < 1e12 (or integer ≤ 15 digits), otherwise scientific. The mantissa of a rounded value has up to 10 significant digits, that of an exact one up to 12.

**Fix n:** n decimal places. From |v| ≥ 1e15 it switches to sci.
**Sci n:** n significant digits (at least 1), always `×10ⁿ`.
**Eng n:** like sci, exponent a multiple of 3.

**Tapping a result**: the representation switches between the standard form and the visibly different one, for this entry only: fraction ↔ decimal for rational values with denominator ≠ 1, integers ↔ decimal for a non-decimal number system. Without a visible alternative nothing happens. `S⇔D` does the same for the calculation on display, and `ENG` switches its engineering notation (6.3). The state is stored in the history as a `DisplayOverride` (`decimal`, `fraction`, `mixedFraction`, `engineering`).

**Number system** (display in auto mode only, integers only): binary, octal or hexadecimal instead of decimal, switchable on the deck page "Bases", in the conversion or via the chip in the top bar (back to decimal); it also applies to input and is kept when the page changes (6.3). Non-integer values fall back to decimal. The base is shown as a subscript on the result (`FF₁₆`), without grouping. Chips, announcements and the linear text form stay decimal.

**Value chips** show their value in the format of the settings, like a result next to them: format mode, digits, decimal separator, grouping and "Prefer fractions". They stay decimal in every number system. This holds in the input, in the history and everywhere else a formula is painted; the value in the chip stays exact.

Rounding: *round half to even* only internally; the display rounds half away from zero, as people expect.

### 10.6 Errors

```dart
sealed class MathError { EditorPath? at; }
// Parse
final class IncompleteExpression   // empty slot, open operator
final class UnexpectedToken(found)
final class InvalidDefinition(reason)   // `≔` with a wrong left side, parameter or body
final class FunctionWithoutCall(name)   // `f` without parentheses
// Evaluation
final class DivisionByZero
final class DomainError(fn)        // ln(0), √(−1) [complex until 1.x], asin(2)
final class UndefinedError(fn, arg) // tan(90°)
final class OverflowError          // result beyond the double range
final class UnknownName(name)      // undefined variable/function
final class CircularDefinition(chain)
final class InvalidArgument(fn, reason) // 3.5! ; nCr(2, 5)
final class ReservedName(name)     // x ≔ 3
final class RecursionTooDeep       // nesting beyond 256 levels
final class InputTooLong           // linear text beyond the length limit (10.3)
```

Message texts live in the app l10n, **not** in the math package. The package only provides type and parameters.
Examples: "Division by zero", "ln needs a positive number", "`a` is not defined", "! needs integers", "tan(90°) is undefined".

### 10.7 Evaluator and compiler

- **`Evaluator.evaluate(Expr, EvalContext) → Result<Value, MathError>`**: tree-walking interpreter on `Value`. Used for calculations, definitions and the preview while typing (definition hint, function card, conversions), which runs **synchronously** on every change. Budget < 2 ms; protected by a recursion depth ≤ 256 and the size limit of 10.4.
- **`Compiler.compile(Expr, Environment, AngleMode, {ans, random}) → CompiledFn`** (`double Function(double x)`): builds a tree of Dart closures once (`double` only, no allocation per call, `NaN` for undefined values, no exceptions). Used for graph, table, mini graph and POI search. Each user function body is compiled **once** and called by value (the argument is evaluated once per call, so nested calls stay linear), variables are embedded as constants. Long flat chains (`a+b+c+…`) are evaluated and compiled iteratively and do not count as nesting. Every workspace change recompiles, which is cheap.
- **`EvalContext`**: `angleMode`, `Environment` (variable values, function definitions), `ans`, `random` (source of `rand`, can be seeded).
- **Function references**: nodes, tokens and expressions name a function by a `FunctionRef`, either `BuiltinRef(id)` or `UserFunctionRef(name)`. Its `id` is the one-string form of stored documents (`sin`, `user:f`), read back by `FunctionRef.parse`.
- **Builtins registry**: a table `BuiltinFunction { id, displayName, linearName, speech, arity, kind, angleIn, angleOut }` in `syntax/`. New functions are **only** added through this registry. Keypad, linear lexer and renderer read the same table. The evaluation is a second table in `eval/`, keyed by the same ID (`BuiltinEval`): the exact evaluation on `Value` and the `double` kernel of the compiler for the arity of the function.

### 10.8 Graphing engine

**Rendering: decision**

| Variant | Assessment |
|---------|------------|
| Chart packages (`fl_chart`, Syncfusion) | built for data series, not for infinite pan/zoom with adaptive sampling; licensing issues ✗ |
| Fragment shader (GPU plot per pixel) | elegant for implicit curves, but complex; line quality is difficult [vision for implicit graphs] |
| **`CustomPainter` with `Path` + custom adaptive sampling** | full control, fast enough, easy to test ✓ |

**Layers** (one `CustomPaint` each in its own `RepaintBoundary`):
1. `GridPainter`: grid, axes, labels. Repaint on viewport change.
2. `CurvesPainter`: all curves. Repaint on viewport or function change.
3. `OverlayPainter`: POIs, trace point, guide line. Repaint on trace or selection; curves are **not** re-sampled for that.
4. Point card as a normal widget (text, buttons, semantics).

**Viewport**

```dart
// Stored, independent of the canvas size.
class GraphViewport {
  final double centerX, centerY;   // world coordinates
  final double unitsPerPxX, unitsPerPxY;
}
// For one canvas size.
class PlotViewport {
  final double centerX, centerY, unitsPerPxX, unitsPerPxY;
  final Size sizePx;
  // derived: xMin/xMax/yMin/yMax, toScreen(x, y) → Offset, toWorld(Offset) → (x, y)
}
```

**Adaptive sampling (per function, per frame)**

```
input: f (compiled), viewport
x range: [xMin − 2px, xMax + 2px]
1. Base grid: a sample point every 2 px (≈ width/2 points).
2. For every interval [a, b] with values fa, fb:
   a) both NaN → gap.
   b) exactly one NaN → find the boundary of the domain by bisection (until the
      interval is < 0.25 px, within the evaluation budget); draw the curve up to there.
   c) both finite:
      probe at t ≈ 0.45 or 0.55 of the interval (alternating by depth, so a
      symmetric curve does not hide behind its midpoint)
      deviation = distance of the probe from the chord, in pixels
      if deviation > 0.5 px and depth < 9 and (b−a) > 0.05 px → subdivide recursively.
3. Discontinuity detection: where the refinement ends with a deviation > 0.5 px and
   the two points are more than 1 px apart in y, one neighbour on each side is
   evaluated. The path is interrupted if the jump is more than four times what the
   curve moves on both sides, if the values run apart as at a pole, or if a
   neighbour is undefined.
4. Clamp y values in screen coordinates to [−4H, 5H] (avoids path overflows).
output: List<Float32List> (polylines), one Path per function built from them.
```

- **Budget:** 10 functions in ≤ 4 ms per frame on a mid-range device (reference: Pixel 6a / iPhone 12). If it is exceeded (measured), the sampling is coarsened during the gesture (base grid 4 px, depth 5, 8 evaluations per step) and re-sampled at full quality 150 ms after the gesture ends.
- **Evaluation budget:** refinement and the search for a domain boundary share a budget of 40 evaluations per base step; unused budget carries over (at most that of 20 steps), so a pole or an edge gets more than a smooth stretch. A function with gaps everywhere (`√sin(1000000x)`) therefore costs no more than a smooth one that oscillates as fast.
- Sampling runs in the main isolate. Closures are cheap, and an isolate round trip per frame would be slower.
- **Cache:** polylines are cached per (function hash, viewport). Pure repainting (e.g. trace) uses the cache.

**POI analysis** (`analysis/`), asynchronous:
- Trigger: selection of a function **or** a viewport change while a selection is active, debounced by 150 ms.
- Runs in `Isolate.run`. The editor rows of the function bodies and the variable values are passed as JSON (no closures); parsing and compiling happen in the isolate. The entry points return a result in every case: request data of the wrong shape (`FormatException`) and an empty range yield an empty result. Any other error is a defect of the analysis; it is rethrown where assertions are enabled (tests, debug builds) and yields the empty result in release builds.
- Range: visible x range ± 25 %.
- **Zeros:** grid search with 800 intervals; sign change with finite values → **Brent's method** (tolerance 1e-14 relative). Candidates with |f(x)| > 1e-9·max(1, |f| scale) are discarded; those are poles as with `tan`.
- **Extrema:** local max/min in the grid (f[i−1] < f[i] > f[i+1] or the reverse) → **Brent minimization** in the interval [x[i−1], x[i+1]] (tolerance 1e-9 relative; a flat extremum cannot be located better). An extremum with |f| < 1e-12, or below 1e-8 of what the curve moves around it, is also a (double) zero, as with `x²`.
- **Intersections:** zeros of `f − g` for all pairs of the selected function and the other visible functions.
- **y-intercept:** `f(0)`, if finite.
- Deduplication: distance < 1e-9 relative or < 0.5 px. At most 50 POIs per function; otherwise only the 50 closest to the viewport center are shown (e.g. for `sin` zoomed far out).
- Result values are displayed with `≈` and 6 significant digits; the full `double` is copied or inserted.

**Mini graph**: 64 × 32 dp in the history, 104 × 56 dp in the current preview (72 × 56 dp on narrow areas). Sampled at the actual size, viewport via auto-fit (8.2) with fixed x ∈ [−10, 10] (DEG and a trigonometric function: ±360). The curve is clipped to the mini graph: a steep function such as `6^x` leaves the fitted y range and must not run on across the card. The `Picture` is cached with its size. The flight to the graph view takes scaling of the whole display into account.

### 10.9 State management: decision

| Variant | Assessment |
|---------|------------|
| `setState` + `InheritedWidget` | too little structure for derived state (the preview depends on input, workspace and settings) ✗ |
| BLoC | a lot of boilerplate for a rather synchronous, derived state ◐ |
| **Riverpod (`flutter_riverpod` 3.x, `Notifier`, without codegen)** | derived state is natural, easy to test, little boilerplate ✓ |

**Decision: Riverpod without code generation** (less build complexity for the implementation).

Central providers:

| Provider | Type | Content |
|----------|------|---------|
| `settingsProvider` | `NotifierProvider<SettingsNotifier, Settings>` | settings including `angleMode` |
| `workspaceProvider` | `NotifierProvider<WorkspaceNotifier, Workspace>` | variables, functions |
| `environmentProvider` | `Provider<Environment>` | derived from the workspace: variable values and function definitions |
| `historyProvider` | `NotifierProvider<HistoryNotifier, HistoryState>` | entries, `ans` |
| `calculatorEditorProvider` | `NotifierProvider<EditorNotifier, EditorState>` | input tree, cursor, undo stack |
| `livePreviewProvider` | `Provider<PreviewState>` | parse + evaluate the input (synchronous); the calculator shows the definition hint and the function card from it, not the value |
| `deckPageProvider` | `NotifierProvider<DeckPageNotifier, int>` | page of the function deck (session only, 6.3) |
| `activeEditorsProvider` | `Provider<ActiveEditors>` | editors with an open keypad; decides where the hardware keyboard types |
| `graphViewportProvider` | `NotifierProvider<GraphViewportNotifier, GraphViewport?>` | viewport (`null` = standard viewport) |
| `graphSelectionProvider` | `NotifierProvider<GraphSelectionNotifier, GraphSelection>` | selected function, trace x, snapped POI, digits of an entered position (8.3) |
| `graphFunctionsProvider` | `Provider<GraphFunctions>` | compiled closures of the visible functions, their errors, functions without points in the viewport |
| `poiProvider` | `FutureProvider<List<Poi>>` | debounced analysis of the selected function |
| `storageProblemProvider`, `storageWriteFailingProvider` | `Provider<StorageProblem?>`, `NotifierProvider<…, bool>` | what went wrong while loading, and whether writing fails (10.10) |

High-frequency state (running pan/zoom, trace drag) does **not** flow through Riverpod per frame but through a `ValueNotifier<GraphViewport>` in the controller of the graph canvas. Only after the gesture ends is it handed to the provider (persistence, POI recalculation). The gestures themselves are a state machine without widgets (`GraphGestures`): the canvas forwards the raw pointer events and implements `GraphGestureHost` (viewport, hit tests, trace, animations). Time comes from the event timestamps; only the long press, which fires without an event, runs on a timer.

**Notifiers.** `state/` holds the providers and notifiers of the app state: settings, workspace, history, the editor notifier with its events (commit error, flight, overwrite, tip, announcement), the numeric fields of range, table and point, the graph state and the wiring to persistence. Small view state stays with its widgets: SHIFT and the letter picker in `keypad/`, the detent of the function list sheet, the visibility of the conversion panel. A notifier changes its own state only. Where one has to tell another something, it calls a method of that notifier (`emit`, `show`, `clear`) and never assigns its state.

**Keys and editors.** There are several editors (calculator input, definition editor in the library, function editor in the graph, the numeric fields of range, table and point), and each has its own keypad. A `VertexKeypad` is created for its `EditorTarget` and puts an `EditorScope` around its keys; `dispatchKeyAction` sends a `KeyAction` to the editor of the enclosing scope. On-screen keys therefore always type into the editor of their host, whatever else is open. The hardware keyboard has no host. `ActiveEditors` knows the editors whose keypad is in the tree, in the order they opened (a keypad claims the keyboard when it is mounted and releases it when it is removed). Keys go to the last of them that can be reached, which means its route is on top and it is not on the hidden page, and to the calculator if there is none. Under a sheet, menu or dialog nothing is typed into. Closing an editor returns to the one that was open before, also when editors nest (graph editor → library → detail).

**Writing definitions.** `WorkspaceNotifier.define` is the only way the app creates or replaces a definition: commit in the calculator, library detail, graph editor, "Save as variable", "Graph ▸" and "Duplicate" all go through it. It takes a `NewVariable` or a `NewFunction` and returns `Defined` (with the definition it replaced, for undo), `DefinitionRejected` (the function would call itself, directly or through other functions) or `NoFreeName` (a function without a name while all names are in use: a new function never takes the name of an existing definition). Whether the body is a valid expression is the caller's business: it evaluates the input and shows the error where it was typed; `saveDefinition` does that for the editors that hold only a body. `test/platform/state_rules_test.dart` checks these rules in the sources: no assignment to the state of another notifier, no definition written past `define`, no fixed fallback name for a new function.

### 10.10 Persistence: decision

| Variant | Assessment |
|---------|------------|
| SQLite (`drift`) | robust, migrations, queries; codegen, oversized for the MVP scope ◐ |
| Hive/Isar | maintenance risk in the past ✗ |
| **JSON files + repository interface** | trivial, transparent, testable, sufficient for < 1000 entries ✓ |

**Decision: JSON files** in the app support directory (`path_provider`):
- `settings.json`, `workspace.json`, `history.json`
- Every file has `{"schemaVersion": 1, "data": …}`. Version 1 is the base. A later version adds one migration function per step (`migrateV1ToV2` …) in `data/migrations.dart`; a document of a newer version than the app knows is left untouched.
- **Atomic writing:** write to `*.tmp` → `flush` → `rename`.
- Writing is debounced (400 ms) and additionally triggered immediately on `AppLifecycleState.paused`/`detached`.
- History: at most **1000 entries**, the oldest are discarded.
- **What is stored is always the editor tree** (`MathRow` JSON) as the source, never the AST. The AST is regenerated on load. That way data stays valid across parser changes.
- From a history search or notebooks [1.x/Vision] onward, `drift` replaces it behind the repository interface.

**Stored data is never replaced silently.** A start always succeeds; what cannot be used is kept:
- A document that cannot be parsed (invalid JSON or UTF-8, wrong envelope) is moved aside as `<name>.corrupt-<timestamp>` and the app starts with defaults for it. The newest three backups per document are kept.
- A document that cannot be read at all (I/O error) or that a newer app version wrote stays in place and is not written in this session. The same applies if the app directory is not available (the store then lives in memory). The app says once that changes are not kept.
- A document that can be read but contains entries that cannot be decoded (a variable, a function whose body does not parse or that lies on a cycle, a history entry, `ans`) is loaded without them. Before the document is written without these entries, a copy of it as it was is kept under the same backup name, and the app says once that entries were left out. If the copy cannot be made, the document is left untouched like an unreadable one. Settings have no entries: a field that cannot be read falls back to its default.
- A write that fails while the app runs (full storage) is logged and reported when it begins, not for every further attempt; the message comes again only after writing has worked in between.

### 10.11 Performance goals

| Metric | Goal |
|--------|------|
| Cold start to a usable keypad | < 800 ms (mid-range) |
| Key press → visible change | ≤ 1 frame |
| Preview computation while typing | < 2 ms (typical expressions) |
| Graph pan/zoom | stable 60 fps, 120 fps on ProMotion devices with ≤ 5 functions |
| POI analysis | < 100 ms until displayed |
| App size | < 25 MB (store download) |

### 10.12 Platform specifics

| Topic | iOS | Android |
|-------|-----|---------|
| Back | edge swipe closes sheets/settings | **predictive back** (`PopScope`), closes sheets |
| Edge to edge | safe areas | `SystemUiMode.edgeToEdge`, transparent system bars |
| Haptics | Taptic types | fallback chain, see 9.10 |
| Sheets | custom sheet component (same physics on both platforms) | ← |
| Dynamic color (Material You) | – | **deliberately not used** (brand identity) |
| Context menu | custom popover | custom popover |
| Text selection/copy | system clipboard | ← |

Principle: look and core behavior stay identical. System conventions only apply to navigation (back), clipboard and accessibility.

### 10.13 Accessibility [MVP basic]

- All keys have `Semantics` labels in spoken form: "sine", "fraction", "square", "square root", "equals".
- The editor produces a **spoken text** from the tree (`toSpeech`, part of the math package): e.g. "fraction, numerator 1, denominator x plus 2, end of fraction".
- Results are announced as a live region (only on commit, not for every preview).
- Contrasts: text ≥ 4.5:1 (`text2` on `bg` meets that in both themes; `text3` only for non-essential content).
- The graph offers screen readers a textual summary per function ("f, zeros at −1.41 and 1.41, minimum at 0, −2").

### 10.14 Internationalization

- Language: **English** only (`flutter_localizations` + ARB).
- Decimal separator by region or setting. The editor tree keeps the separator as typed (`.` or `,`) and paints it in the active one; values, the linear text form and the numeric fields use `.`.
- **Argument separator** in the display: always `,`. In the editor, arguments are structural slots, so the separator is only presentation and does not have to be typed. When pasting linear text `,` and `;` are both accepted (heuristic in A.3).
- Function names stay international (`sin`, `ln`, `log`); `tan` is not localized to "tg".

### 10.15 Testing

| Level | Tool | Content | Enforced by |
|-------|------|---------|-------------|
| Math package unit | `package:test` | parser, evaluator, value arithmetic, formatting, editor operations, sampling, POIs | CI job `math` |
| Property based | custom generator (seeded `Random`, one seed per round) | rows survive the JSON round trip; a row and `fromLinear(toLinear(row))` have the same parsed meaning; AST → row → AST is stable; editor: arbitrary op sequences never produce invalid trees/cursors, `⌫` undoes an insert, `◀`/`▶` are inverse | CI job `math`; 24 rounds of 60 to 500 cases per property (the op sequences a quarter of that); `VERTEX_PROPERTY_ROUNDS` sets the number of rounds for a longer search |
| Golden | `matchesGoldenFile` | math rendering (fractions, nested, roots, parentheses, placeholders) in light and dark | CI job `app` (Linux, where the images were rendered; the macOS builds of Codemagic leave them out); all structure types |
| Widget | `flutter_test` | typing flows (UC1–UC10), commit/errors, history interactions, layouts, accessibility | CI job `app` |
| App unit | `flutter_test` | notifiers and the definition path, codecs and store (including damaged documents and failed writes), layout math, graph gestures (`GraphGestures` against a stand-in canvas, timeouts on the test clock) | CI job `app` |
| Structure | `flutter_test` | layering of `lib/` (allowed imports, no cycles, no import leaving `lib/`; 10.1), state rules (10.9), the repository tree (16.1) and the dependency table (16.3) of this document | CI job `app`; `test/platform/` |
| Platform files | `flutter_test` | Android resources and backup rules, CI configuration, scripts, store texts, the public privacy and support texts | CI job `app` |
| Integration | `integration_test` | start through `main()` with persistence; walkthrough calculator → history → table → graph → POI with store screenshots | manually: Codemagic workflow `ios-screenshots`, or locally on a device |
| Performance | unit tests | sampling stays linear in the number of evaluations; no hangs | CI, as a smoke test only |

Not measured automatically: line coverage (the aim for `vertex_math` remains 90 % and above; check it locally with `dart test --coverage=coverage`) and frame times (budgets in chapter 10; measure in profile mode on a device before a release). There are no goldens for the keypad and for whole screens; widget tests cover their layout instead.

**Editor test notation** (binding, implemented in the math package as `debugString`; together with the S-expression notation `toSExpr` of appendix B.3 it is exported by `package:vertex_math/testing.dart`, not by the engine API): LaTeX-like, cursor as `|`, empty slots as `□`.
Example: `insert("1"), fraction(), insert("x+2")` → `\frac{1}{x+2|}`.
Tests are written as tables: `(start state, ops, end state)`. Cases see appendix B.

---

## 11. Data models and central components

### 11.1 Editor tree (`vertex_math/editor`)

All classes are **immutable** (`final` fields, `==`/`hashCode` by value). Operations return new trees via copy-on-write along the path. That makes undo trivial (a stack of `EditorState`) and fits Riverpod.

```dart
final class MathRow {
  final List<MathNode> nodes;          // never changed in place
}

sealed class MathNode { const MathNode(); }

final class CharNode extends MathNode {          // '0'-'9', '.', ',', '+', '−', '×', '÷', 'a'-'z'
  final String char;
}
enum SymbolKind { pi, e, ans, assign, degree, percent, factorial }
final class SymbolNode extends MathNode { final SymbolKind kind; }

final class FractionNode extends MathNode {
  final MathRow? whole;          // only for a mixed fraction
  final MathRow numerator, denominator;
}
final class SupNode extends MathNode { final MathRow exponent; }
final class RootNode extends MathNode { final MathRow? index; final MathRow radicand; }
final class ParenNode extends MathNode { final MathRow content; }
final class AbsNode extends MathNode { final MathRow content; }
final class FuncNode extends MathNode {
  final FunctionRef function;    // BuiltinRef('sin'), BuiltinRef('log_base') or UserFunctionRef('f')
  final MathRow? base;           // only for log_base
  final List<MathRow> args;      // length = arity
}
final class SciExpNode extends MathNode { final MathRow exponent; }
final class ValueChipNode extends MathNode {
  final Value value;
  final String? sourceHistoryId;
}

// Slots of a node in a fixed order (for navigation):
extension Slots on MathNode { List<MathRow> get slots; MathNode withSlot(int i, MathRow row); }
```

**Cursor and state**

```dart
final class PathStep { final int nodeIndex; final int slotIndex; }
final class EditorPath { final List<PathStep> steps; }   // empty = root row
final class Cursor { final EditorPath row; final int index; }

final class EditorState {
  final MathRow root;
  final Cursor cursor;
  final EditorPath? markedStructure;   // for two-step deletion (7.5)
}
```

**Operations** (pure functions `EditorState → EditorState`):

```dart
abstract final class EditorOps {
  static EditorState insertChar(EditorState s, String c);
  static EditorState insertBaseDigit(EditorState s, String digit, int radix); // HEX/OCT/BIN literal with prefix
  static EditorState typeLetter(EditorState s, String letter); // hardware keyboard: letters become names
  static EditorState insertSymbol(EditorState s, SymbolKind k);
  static EditorState toggleSign(EditorState s);        // ± on the operand at the cursor
  static EditorState insertFraction(EditorState s);   // smart fraction
  static EditorState insertMixedFraction(EditorState s);
  static EditorState insertPower(EditorState s, {MathRow? exponent, bool cursorInside = true});
  static EditorState insertRoot(EditorState s, {bool withIndex = false});
  static EditorState insertParen(EditorState s);
  static EditorState closeParen(EditorState s, {bool all = false}); // returns s unchanged if not possible
  static EditorState insertAbs(EditorState s);
  static EditorState insertFunc(EditorState s, FunctionRef function, {bool adoptOperand = false});
  static EditorState insertSciExp(EditorState s);
  static EditorState insertValueChip(EditorState s, Value v, {String? sourceId});
  static EditorState insertRow(EditorState s, MathRow row);  // paste/examples
  static EditorState backspace(EditorState s);
  static EditorState backspaceLiteral(EditorState s, {int radix = 10}); // also removes an emptied prefix
  static EditorState moveLeft(EditorState s);
  static EditorState moveRight(EditorState s);
  static EditorState setCursor(EditorState s, Cursor c);
  static EditorState clear(EditorState s);
}
```

Every operation additionally returns an `EditFeedback` (`ok | rejected`) so the app can trigger the matching haptics. The return type is therefore `(EditorState, EditFeedback)`.

**Serialization** (compact JSON, stable across versions):

```json
{"t":"row","n":[
  {"t":"c","v":"2"},
  {"t":"frac","num":{"t":"row","n":[{"t":"c","v":"1"}]},"den":{"t":"row","n":[{"t":"c","v":"x"}]}},
  {"t":"sup","e":{"t":"row","n":[{"t":"c","v":"2"}]}},
  {"t":"fn","id":"sin","a":[{"t":"row","n":[]}]},
  {"t":"chip","v":{"r":["1","3"]}}
]}
```

A function node stores `FunctionRef.id` in `"id"`: the registry ID of a builtin, `user:f` for the user function `f`. A mixed fraction adds its whole part as `"whole"`.

### 11.2 AST (`vertex_math/syntax`)

```dart
sealed class Expr { final EditorPath? source; }
final class NumberLit extends Expr { final RationalValue value; }  // plus the notation of a `×10ⁿ` literal (`sci`)
final class ConstRef extends Expr { final MathConst c; }          // pi, e
final class VarRef extends Expr { final String name; }            // including 'x'
final class AnsRef extends Expr {}
final class ValueLit extends Expr { final Value value; }          // from a ValueChip
final class Unary extends Expr { final UnaryOp op; final Expr operand; }          // neg
final class Binary extends Expr {
  final BinaryOp op;            // add, sub, mul, div, pow
  final Expr left, right;
  final bool implicit;          // implicit multiplication (for toLinear/spoken text)
  final bool structural;        // from FractionNode/SupNode (for toLinear)
}
final class Postfix extends Expr { final PostfixOp op; final Expr operand; }   // factorial, percent, degree
final class PercentOf extends Expr { final BinaryOp op; final Expr base, percent; } // a ± b %
final class Call extends Expr { final FunctionRef function; final List<Expr> args; }  // builtins + user
final class RootExpr extends Expr { final Expr? index; final Expr radicand; }

sealed class Statement {}
final class ExprStatement extends Statement { final Expr expr; }
final class VarDefinition extends Statement { final String name; final Expr body; }
final class FuncDefinition extends Statement { final String name; final String param; final Expr body; }
```

An expression is a "function of x" when `freeVariables == {'x'}` holds after the resolve step.

### 11.3 Workspace, history, settings

```dart
final class VariableDef {
  final String name;
  final MathRow source;        // as entered (for editing)
  final Value value;           // snapshot
  final DateTime updatedAt;
}

final class FunctionDef {
  final String name;
  final String param;          // always 'x' in the MVP
  final MathRow body;
  final int colorIndex;        // index into the function palette
  final bool visible;          // in the graph
  final DateTime createdAt, updatedAt;
}

final class Workspace {
  final Map<String, VariableDef> variables;
  final Map<String, FunctionDef> functions;
  final int revision;          // incremented on every change (cache key)
}

enum HistoryKind { calculation, function, variableDefinition, functionDefinition }

final class HistoryEntry {
  final String id;             // creation time in µs plus a counter
  final HistoryKind kind;
  final MathRow input;
  final Value? result;         // for calculation
  final String? definedName;   // for definitions
  final AngleMode angleMode;   // snapshot
  final DisplayOverride? display; // chosen for this entry: decimal | fraction | mixedFraction | engineering
  final DateTime createdAt;
}

final class Settings {
  final ThemePreference theme;            // system | light | dark
  final bool appearanceChosen;            // false until the choice of the first launch (5.5)
  final NumberFormatMode formatMode;      // auto | fix | sci | eng
  final int formatDigits;                 // 0…12
  final DecimalSeparatorPref separator;   // system | comma | point
  final bool digitGrouping;
  final bool preferFractions;
  final int displayBase;                  // 2 | 8 | 10 | 16 (auto mode), not stored
  final AngleMode angleMode;              // current mode
  final AngleStartPref angleStart;        // last | deg | rad
  final bool haptics;
  final GraphPrefs graph;                 // showGrid, showLabels, lastViewport
  final Set<String> seenTips;             // one-time tips
  final DateTime? reviewAskedAt;          // last request for the store's rating dialog (null = never)
}
```

**Rating request.** The App Store build asks the system for the store's rating dialog (`state/review_prompt.dart`, `design/store_review.dart`): two seconds after a new history entry, once the history holds at least 10 entries from at least 3 different days, and at most every 120 days. The system decides whether the dialog appears; the app learns nothing about the rating. Other builds never ask.

### 11.4 Central UI components (app)

| Component | Responsibility |
|-----------|----------------|
| `MathView` | Renders a `MathRow` read-only (history, lists, key labels). `LeafRenderObjectWidget`, uses `math_render`. |
| `MathEditorView` | `MathView` + cursor, placeholder highlight, hit test, cursor drag, magnifier, auto-shrink, horizontal scrolling. |
| `VertexKeypad` | Toolbar, deck, main field; variants `full`/`numeric`/`landscape`; sends `KeyAction` to the editor it was created for (`EditorScope`, 10.9). |
| `VxKey` | Base key: pointer-down trigger, pressed state, haptics, semantics, repeat. |
| `HistoryStream` | List (reverse, lazy), entry kinds, context menu. Hosted by the history sheet (`showHistorySheet`), on the phone in landscape by the calculator page. |
| `FormattedValueView` | renders a `FormattedNumber` (including `×10ⁿ`, `=`/`≈`, grouping). |
| `FunctionCard` | Mini graph + actions (Graph ▸, Table). |
| `GraphCanvas` | Viewport `ValueNotifier`, three painter layers, point card, animations; the gestures are in `GraphGestures` (10.9). |
| `FunctionListSheet` | List + editor, detents. |
| `VxSheet` | Custom modal sheet: one height (detent), drag down to close (no Material BottomSheet look). |
| `VxPopover`, `VxSnackbar`, `VxSegmented`, `VxDialog` | Base components in the design system. `VxSnackbar` asks a `VxSnackbarInset` above it what occupies the bottom of the screen; the keypad layer answers (`KeypadSnackbarInset`), the design system does not know the keypad. |
| Table sheet (`showTableSheet`) | Table with lazy rows. |

`KeyAction` is a `sealed` type that the editor notifier maps to `EditorOps`: `InsertCharAction('7')`, `FuncAction(BuiltinRef('sin'))`, `FractionAction()`, `PowerAction()`, `SquareAction()`, `CommitAction()`, `BackspaceAction()`, `ClearAction()`, `MoveLeftAction()`, `MoveRightAction()`, `UndoAction()`, `RedoAction()` … It is defined in `state/`, next to the notifier that interprets it; the keypad and the hardware keyboard only create actions.

---

## 12. MVP scope

### 12.1 MVP (1.0): content

**Calculator**
- [x] Structured editor with all nodes from 7.2 and the rules from 7.3–7.5
- [x] Commit, errors with a jump to the position; while typing the definition hint, the function card and the conversions follow the input (no numeric preview)
- [x] History (persisted, 1000 entries) as a sheet: tap on an expression = edit, tap on a result = toggle its representation, long press on a result = menu (save as variable, copy)
- [x] `ans`, automatic `ans` when starting with an operator
- [x] Functions: `sin cos tan` and inverses, `sinh cosh tanh` and inverses, `ln log logₙ`, `eˣ 10ˣ`, `√ ⁿ√`, `x² x³ xʸ x⁻¹`, `|x|`, `±`, `n!`, `%`, `nCr nPr`, `floor ceil round`, `mod div gcd lcm`, `min max`, `rand`, `°`, mixed fractions
- [x] Constants `π`, `e`; sheets with physical and mathematical constants (`CONST`, `MATH`, 6.9)
- [x] SHIFT with a second function on every key of "Basic" and "More" (6.3)
- [x] Number systems HEX/DEC/OCT/BIN for input and display, with conversion (6.3)
- [x] `STO`/`RCL` with the letter picker, `S⇔D` and `ENG`
- [x] DEG/RAD
- [x] Exact rational numbers, fraction display, `=`/`≈`
- [x] Number formats Auto/Fix/Sci/Eng, decimal separator, grouping
- [x] Variables (snapshot) and functions `f(x)` (live), library
- [x] Copy of values (result menu, conversion row, point card, table row); copy and paste of the input as linear text with a hardware keyboard

**Graph**
- [x] up to 10 visible functions `y = f(x)`, pan/zoom/inertia/double tap, axis lock
- [x] Trace with snapping, point card, "Insert into calculation", entering x or y of the point
- [x] Zeros, extrema, intersections, y-intercept
- [x] Gaps in the domain handled correctly
- [x] Auto-fit, reset, custom range
- [x] Live editing in the sheet

**Calculator ↔ graph ↔ table**
- [x] Function card with mini graph, "Graph ▸", "Table"
- [x] Table of values (start/step, several columns)

**Platform and quality**
- [x] iOS + Android, portrait + landscape, tablet layouts (compact/medium/expanded)
- [x] Light/dark/system, haptics, animations including reduced motion
- [x] English UI
- [x] Choice of the appearance on the first launch (5.5), privacy page
- [x] Basic accessibility (10.13)
- [x] Basic hardware keyboard (6.7)

### 12.2 Deliberately not in the MVP

| Feature | Reason | Target |
|---------|--------|--------|
| Variable sliders in the graph | needs live binding of variables, its own UX concept | 1.1 |
| Text selection in the editor (range) | complex interaction | 1.1 |
| History search | low priority with 1000 entries | 1.1 |
| Manual function color | nice to have | 1.1 |
| Numeric derivative/integral, Σ/Π | new structure nodes | 1.2 |
| Equation solver | its own lens, its own UX concept | 1.2 |
| Statistics/lists | data table, its own UX concept | 1.3 |
| Complex numbers | new value type, formatting | 1.4 |
| Parametric/polar graphs | new kinds of functions | 1.5 |
| Matrices/vectors | new editor structures | 1.6 |
| CAS, implicit graphs, notebooks, sync, exam mode | vision | 2.x |

### 12.3 Quality criteria for the MVP (definition of done)

- All use cases UC1–UC10 work without errors on an iPhone (SE size and Pro Max) and on a mid-range Android device.
- No display of `NaN`, `Infinity`, `E+` or floating point artifacts (`0.30000000000000004`) anywhere.
- No layout overflows at system text 1.3× and in split screen (Android).
- All goldens (math rendering) exist in light and dark.
- 60 fps while panning the graph with 5 functions on the reference device (profile mode).
- Coverage of `vertex_math` ≥ 90 % (measured locally, not a CI gate).

---

## 13. Roadmap after the MVP

### 1.1: polish and interaction
- **Variable sliders:** if a variable is used in a visible function, the function list shows a slider (range editable, default −10…10, step automatic). For this a *live mode* for variables is introduced: values from sliders count as "live".
- Range selection in the editor (long press + handles), cut/copy/paste of subexpressions
- History search, pinning entries
- π axis labels, manual function color, line style
- Setting "Large keypad"
- Home screen widget "quick calculator" (iOS/Android) [to be checked]

### 1.2: calculus lenses
- Structure nodes `d/dx`, `∫ₐᵇ`, `Σ`, `Π` (numeric: higher-order central differences, Gauss–Kronrod quadrature)
- **Solve lens:** an equation with `x` (`x² = 2`) shows "Solve" as a preview → a list of all numeric solutions in the range (reusing the POI engine), in the graph as intersections of two curves
- Derivative graph can be switched on (`f'`)
- Integral shaded as an area in the graph

### 1.3: statistics and data
- Lists `{1, 2, 3}`, list functions (mean, median, sd, …)
- Data table (its own view) → scatter plot → regression (linear, quadratic, exponential) as a function

### 1.4: complex numbers
- `ComplexValue`, `i`, Cartesian/polar presentation, `√(−1)` returns a result instead of an error (setting "Real / Complex")

### 1.5: more graphs
- Parametric `(x(t), y(t))`, polar `r(θ)`, inequalities in x (shaded), points and point lists

### 1.6: linear algebra
- Matrix/vector structure nodes (2D grid in the editor), determinant, inverse, solving linear systems

### Vision (2.x+)
- **CAS:** symbolic simplification, derivatives, exact solutions (`√2` instead of `≈ 1.414`); results as exact expressions
- **Implicit graphs** `x² + y² = 1` (marching squares on GPU/isolate)
- **Notebooks:** named worksheets with history, definitions, graph states; export as PDF/image
- **Handwriting** on the iPad with Apple Pencil
- Units (physical constants: MVP, 6.9)
- Sharing via link, optional sync
- Exam mode (lock functions, visibly marked)

---

## 14. Technical risks

| Risk | Probability / impact | Countermeasure |
|------|----------------------|----------------|
| **The structured editor is harder than expected** (edge cases for cursor/deleting) | high / high | Editing logic as pure functions in the math package; property tests (invariants: cursor always valid, tree always well formed); do not extend the rules from 7.3–7.5 before they are fully tested |
| **Custom math layout engine:** metrics, baseline, pixel rounding | medium / high | One bundled font; golden tests early; layout constants centrally in `MathStyle` |
| Floating point artifacts and precision errors | medium / high (trust!) | Hybrid numbers, exact DEG tables, snapping, a formatter with tests for known problem cases (appendix B) |
| BigInt explosion (`(1/3)^1000`, `1000!` in loops) | medium / medium | Bit limit 4096 → fallback to double; exponent limit; recursion depth |
| Sampling errors for pathological functions (`sin(1/x)`, `tan`) | high / medium | Depth limit, discontinuity heuristic, clamping; accepted residual risk: the look near accumulation points is only approximate |
| Wrong POIs (a pole as a zero) | medium / medium | Residual check |f(x)| after Brent; tests with `tan`, `1/x`, `floor` |
| Gesture conflicts (pan vs. trace, deck swipe vs. keys) | medium / medium | Clear rules (8.2, 6.4); raw pointer events and one state machine per canvas (`GraphGestures`, 10.9); tests on real devices |
| Inconsistent haptics on Android | high / low | Fallback chain; haptics never as the only feedback |
| Latency of the keypad (perceived) | low / high | Pointer-down trigger; no `GestureDetector` delays (no double-tap recognizer on keys!); profiling |
| Screen readers and custom-painted mathematics | medium / medium | Spoken text from the tree; a semantics node per input; test with VoiceOver/TalkBack before release |
| Riverpod rebuild storms while typing | low / medium | `select`, derived providers, measuring in the DevTools performance tab |
| Package dependencies become outdated | medium / low | Keep them minimal (16.3); the math package depends on `meta` only |

---

## 15. Open product decisions

Vertex 1.0 is built with the **default** in each case. The questions stay open for later versions.

| # | Question | Options | Default for the MVP |
|---|----------|---------|---------------------|
| 1 | Business model | free · one-time purchase · freemium (Pro: CAS, notebooks, statistics) · subscription | free, no ads, no paywall hooks in the code |
| 2 | Default angle mode | DEG (school, everyday) · RAD (university) | **DEG** |
| 3 | Precedence of implicit multiplication | higher than `× ÷` (`1÷2x = 1/(2x)`) · equal (`= x/2`) | **higher** (see A.1) |
| 4 | Variables: snapshot or live | snapshot · live | **snapshot** (live from 1.1 via sliders) |
| 5 | Exam mode | yes (when) · no | no |
| 6 | Minimum OS | iOS 15/16 · Android 8/10 | **iOS 16, Android 8 (API 26)** |
| 7 | Telemetry/crash reporting | none · anonymous opt-in (Sentry or similar) | none; 1.0 has no telemetry and no interface for it |
| 8 | Names of the deck tabs | Sci/Inv/… · Basic/Sys/… | **Basic/Bases/More**. `SHIFT` in the toolbar |
| 9 | Key click sound | offer · do not offer | **not** in 1.0 |
| 10 | Tablet priority | store launch with an optimized iPad · later | MVP with the expanded layout, but without iPad-specific extras |
| 11 | Maximum number of functions | 10 · unlimited | 10 visible in the graph; 22 names for variables and functions together |

---

## 16. Recommendations for the implementation

### 16.1 Repository structure

```
vertex/
├── docs/
│   ├── vertex-concept.md          (this document)
│   ├── store-listing.md           (store texts and release checklists)
│   ├── releasing.md               (how the store builds are made)
│   └── screenshots/               (images of the README)
├── packages/
│   └── vertex_math/
│       ├── lib/
│       │   ├── vertex_math.dart   (public API, exports only)
│       │   ├── testing.dart       (test notations debugString and toSExpr, exports only)
│       │   └── src/
│       │       ├── foundation/    (result.dart, errors.dart, path.dart, function_ref.dart, chars.dart)
│       │       ├── number/        (value.dart, rational.dart, ops.dart, format.dart, trig_exact.dart, real_math.dart)
│       │       ├── syntax/        (builtins.dart, tokens.dart, lexer.dart, parser.dart, ast.dart, sexpr.dart)
│       │       ├── editor/        (nodes.dart, cursor.dart, state.dart, ops.dart, json.dart, linear.dart, tokenize.dart, base_literal.dart, debug.dart, speech.dart)
│       │       ├── eval/          (builtin_eval.dart, constants.dart, environment.dart, resolver.dart, evaluator.dart, compiler.dart)
│       │       ├── workspace/     (definitions.dart, dependencies.dart, pipeline.dart)
│       │       └── analysis/      (sampling.dart, brent.dart, poi.dart, poi_request.dart, fit.dart, isolate_env.dart, request_json.dart)
│       └── test/                  (mirrors the structure of src/)
├── lib/
│   ├── main.dart
│   ├── app/                       (vertex_app.dart, app_shell.dart, licenses.dart)
│   ├── features/
│   │   ├── calculator/            (calculator_page.dart, input_zone.dart, history_stream.dart, history_sheet.dart, formatted_value.dart, commit_flight.dart, function_card.dart, base_panel.dart, store_as.dart)
│   │   ├── graph/                 (graph_page.dart, graph_canvas.dart, graph_gestures.dart, graph_summary.dart, function_list_sheet.dart, function_sidebar.dart, function_panel.dart, point_card.dart, point_sheet.dart, range_sheet.dart, number_field.dart)
│   │   ├── library/               (library_sheet.dart, definition_detail.dart)
│   │   ├── table/                 (table_sheet.dart)
│   │   ├── settings/              (settings_page.dart, settings_widgets.dart, appearance_choice.dart, about_page.dart, privacy_page.dart, licenses_page.dart)
│   │   └── shared/                (error_messages.dart, number_text.dart, graph_canvas_key.dart)
│   ├── keypad/                    (layout_spec.dart, vx_key.dart, vertex_keypad.dart, function_deck.dart, key_toolbar.dart, pickers.dart, letter_picker_state.dart, shift.dart, dispatch.dart, mounted_keypads.dart, hardware_keyboard.dart, speech.dart)
│   ├── math_editor/               (math_editor_view.dart)
│   ├── graph_render/              (grid.dart, grid_painter.dart, curves_painter.dart, overlay_painter.dart, graph_controller.dart, mini_graph.dart)
│   ├── state/                     (settings.dart, workspace.dart, definitions.dart, history.dart, persistence.dart, key_action.dart, editor_notifier.dart, editor_events.dart, active_editors.dart, numeric_fields.dart, preview.dart, areas.dart, deck_page.dart, graph.dart, graph_bridge.dart, analysis.dart, failure_log.dart, review_prompt.dart)
│   ├── data/                      (json_store.dart, repositories.dart, codecs.dart, migrations.dart, persistence.dart)
│   ├── math_render/               (math_style.dart, layout.dart, painter.dart, hit_test.dart, math_view.dart)
│   ├── model/                     (settings.dart, history.dart, viewport.dart)
│   ├── design/                    (tokens.dart, colors.dart, typography.dart, theme.dart, motion.dart, haptics.dart, store_review.dart, text_scale.dart, breakpoints.dart, region.dart, widgets/)
│   └── l10n/                      (app_en.arb)
├── assets/fonts/                  (Inter variable, roman + italic)
├── assets/icon/                   (source of the app icon)
├── test/                          (mirrors lib/; platform/ checks the repository itself, regression/ and a11y/ go across features)
├── integration_test/              (start through main(), store screenshots)
├── test_driver/                   (driver that saves the screenshots)
├── android/, ios/                 (platform projects)
├── PRIVACY.md, SUPPORT.md         (privacy and support texts for the stores)
├── scripts/                       (app icons, install on an Android device)
├── .github/workflows/             (CI)
├── codemagic.yaml                 (iOS builds)
└── pubspec.yaml
```

### 16.2 Order (milestones)

Every milestone ends with green tests and a runnable app.

| M | Content | Acceptance |
|---|---------|------------|
| **M0** Setup | Flutter project, package `vertex_math`, lints, CI (analyze + test), fonts, design tokens, empty `AppShell` with segment | CI green; the app starts light/dark |
| **M1** Numbers & parser | `Value`, rational arithmetic, formatter, linear lexer, Pratt parser, AST, evaluator, builtins, errors | all tests from appendix B.1–B.3 green (entered linearly) |
| **M2** Editor model | nodes, cursor, all `EditorOps`, JSON, `debugString`, `toLinear`/`fromLinear`, linearizer → parser | tests B.4 green; property tests green |
| **M3** Math rendering | `math_render`: layout, paint, caret, hit test; `MathView`; goldens | goldens for all node types |
| **M4** Calculator screen | keypad (all zones, variants), `MathEditorView`, preview, commit, history, error display, haptics, animations | UC1–UC4, UC10 as widget tests |
| **M5** Workspace & persistence | variables, functions, library, JSON store, settings screen | UC6, UC7; a restart keeps all data |
| **M6** Graph | viewport, gestures, grid, sampling, curves, function list sheet, live editing | pan/zoom smooth; gaps in the domain correct (B.5) |
| **M7** Analysis & bridge | POIs, trace, point card, function card with mini graph, Graph ▸, auto-fit, table | UC5, UC8, UC9 |
| **M8** Adaptive & polish | landscape, tablet, hardware keyboard, accessibility, reduced motion, l10n, empty states, tips | DoD 12.3 met |

### 16.3 Dependencies (keep minimal)

| Package | Purpose |
|---------|---------|
| `flutter_riverpod` | state management |
| `path_provider` | storage location |
| `flutter_localizations`, `intl` | l10n |
| `haptic_feedback` | semantic haptics (9.10) |
| `flutter_lints` | lints (dev) |
| `flutter_test`, `integration_test`, `flutter_driver`, `fake_async` | tests (dev) |
| `vertex_math` | **no** dependencies except `meta` (dev: `test`, `flutter_lints`) |

Icons need no package: the few line icons are drawn in `design/widgets/vx_icons.dart`.

Explicitly **not** to be used: `math_expressions`, `flutter_math_fork`, chart packages, `go_router` (unnecessary for the MVP), `get`/`getx`, Hive/Isar, Material components with a visible Material look (`ElevatedButton`, `BottomSheet`, `SnackBar`, `Slider`). `MaterialApp` is allowed as the foundation, but with a custom `ThemeData` that neutralizes ripple (`splashFactory: NoSplash.splashFactory`) and Material colors. Shared visible components come from `design/widgets`; keys and controls that belong to one feature live with it. One exception to the rule exists: the constants sheets (6.9) are Material bottom sheets with `InkWell` rows.

### 16.4 Concrete implementation rules

1. **Dart 3 throughout:** `sealed` classes + `switch` expressions with exhaustiveness checking for nodes, AST, values, errors and KeyActions. No `dynamic`.
2. **Immutable data classes** with handwritten `==`/`hashCode`/`copyWith` (no `freezed`, to avoid codegen).
3. **No exceptions for expected math errors.** The evaluator returns `Result<Value, MathError>` (our own lean `Result` type). The compiler returns `NaN`.
4. **Constants in one place:** layout, animation and haptics values that several places share live in `design/tokens.dart`, `design/motion.dart` or `math_render/math_style.dart`. A value that belongs to one component only is a named constant of that component.
5. **Do not build keys with `GestureDetector(onTap)`.** Instead use `Listener` (`onPointerDown`/`Up`/`Cancel`) for main field keys, so there is no arena delay and multi-touch works. Deck keys use `Listener` + a manual slop check (12 dp) so the deck `PageView` stays swipeable.
6. **Preview without debounce** (synchronous, 10.7).
7. **Graph viewport** only in a `ValueNotifier` during gestures; the painters listen to it directly (`CustomPainter(repaint: notifier)`).
8. **Cache text measurement** (`TextPainter` per glyph string/size/style, LRU 512 entries).
9. **Builtins only through the registry** (10.7). Linear lexer, renderer, spoken text and error texts read from there; the key labels are set next to the builtin ID in `keypad/layout_spec.dart`.
10. **Every bug fix in the math package gets a regression test** in the matching table.
11. **No feature flags or placeholder UI for 1.x features** in the MVP. Preparation only happens through open structures (`sealed` extensible, registry, repository interface).
12. **Test rules first, then UI:** for M2, no widget work on the editor starts before the op tests from appendix B.4 are green.

### 16.5 What the implementing agent may decide itself

- internal names of helper functions and files below the given structure
- implementation details of the algorithms, as long as behavior and tolerances from this document are met
- pixel-level fine-tuning within the tokens (±2 dp) when a golden comparison on real devices suggests it

Everything else (new keys, different navigation, additional modes, new dependencies) requires asking back.

---

## Appendix A: Grammar and syntax

### A.1 Precedence and associativity (from weak to strong)

| Level | Construct | Associativity | Note |
|-------|-----------|---------------|------|
| 0 | `≔` (top level only, once) | – | definition |
| 1 | `+ −` (binary) | left | including the percent special rule |
| 2 | `× ÷` (explicit) | left | |
| 3 | unary `−`, `+` | right | `−2² = −4`, `2 × −3` allowed |
| 4 | **implicit multiplication** | left | `1÷2x = 1÷(2x)`; `2π r` |
| 5 | postfix: `Sup` (power), `!`, `%`, `°` | left, in input order | exponents are separate slots, so there is no ambiguity for `2^3^2` (the structure determines the binding) |
| 6 | primary: number, number+`SciExp`, constant, variable, `ans`, ValueChip, fraction, root, parenthesis, absolute value, function call | | |

Unary minus is below implicit multiplication: `−2x = −(2x)`. For `2^−1` as linear text: the exponent is an expression of its own, so it is allowed.

**Implicit multiplication arises** between two consecutive primary/postfix expressions if the right element is **not** a number directly adjacent to a number (the lexer rules that out). Examples: `2x`, `2(3)`, `(1)(2)`, `x sin(x)`, `2√3`, `3!2` (= 3!·2), `ab`.

**User function call vs. multiplication:** in the editor, calls are `FuncNode(UserFunctionRef('f'))`, so they are unambiguous. In linear text `f(…)` is a call **if** `f` is a defined function, otherwise `f·(…)`.

**Percent special rule:** if the right operand of a binary `+`/`−` is an expression whose outermost node is `Postfix(percent)`, a `PercentOf` results: `a + b% = a·(1 + b/100)`, `a − b% = a·(1 − b/100)`. Otherwise `b% = b/100` applies (so `50 × 10% = 5`). A parenthesized group is a number and never the percent operand: `100 + (10%) = 100.1`, whereas `100 + (10)% = 110`.

**Degree postfix:** `30°` returns the value in the *current* angle unit, so `30·π/180` in RAD mode (as a `RealValue`) and `30` in DEG mode.

### A.2 EBNF (over the token stream)

```
statement   = definition | expr ;
definition  = NAME ASSIGN expr
            | NAME LPAREN NAME_X RPAREN ASSIGN expr       (* linear *)
            | USERFUNC_HEAD ASSIGN expr ;                  (* editor: FuncNode(UserFunctionRef('f'), args=[x]) *)
expr        = additive ;
additive    = multiplic { ( "+" | "−" ) multiplic } ;
multiplic   = unary { ( "×" | "÷" ) unary } ;
unary       = ( "−" | "+" ) unary | implicit ;
implicit    = postfix { postfix } ;                        (* a sequence = implicit multiplication *)
postfix     = primary { SUP(expr) | "^" tight | "!" | "%" | "°" } ;
tight       = [ "−" | "+" ] postfix ;                      (* linear "^" or "**": right-associative *)
primary     = NUMBER [ SCIEXP(expr) ]
            | CONST | NAME | ANS | VALUECHIP
            | FRACTION(expr, expr)
            | ROOT([expr], expr)
            | PAREN(expr) | ABS(expr)
            | FUNC(id, [base expr], {expr})
            | LPAREN expr RPAREN                           (* linear only *)
            | NAME LPAREN [ expr { ARGSEP expr } ] RPAREN  (* linear, only if NAME is a function:
                                                              builtins with their arguments, sqrt(a),
                                                              root(n, a), rand(), user functions *)
            | "√" primary                                  (* linear only *)
            ;
```

Structure tokens (`FRACTION(...)` etc.) carry their slot contents as separate token streams that are parsed recursively with `expr`. An empty slot results in `IncompleteExpression` with the path of the slot.

### A.3 Linear text (copy/paste/tests)

| Construct | Linear (`toLinear`) | `fromLinear` additionally accepts |
|-----------|---------------------|-----------------------------------|
| Fraction | `(a)/(b)` (omit parentheses when atomic: `1/x`) | `a/b` |
| Power | `a^n` for a single operand, otherwise `a^(n+1)` | `a**n` |
| Root | `sqrt(a)`, `root(n, a)` | `√a` |
| Absolute value | `abs(a)` | `|a|` |
| Multiplication | `*` (implicit stays implicit) | `×`, `·` |
| Division | `/` | `÷`, `:` |
| Minus | `-` | `−` |
| π, e | `pi`, `e` | `π` |
| Scientific | `1.5E3` | `1.5e3`, `1,5E3` |
| Base literal | `0b101`, `0o17`, `0xaf` (stays source text) | upper case (`0XAF`); `fromLinear` turns it into decimal digits |
| log to a base | `log_b(2, x)` | |
| Definition | `f(x) := …`, `a := …` | `≔` |
| Decimal | `.` | `,` if there is no argument list, or by heuristic: `1,5` without an enclosing function with several arguments → decimal |

`fromLinear` produces an **editor tree**: every explicit division (`/`, `÷`, `:`) becomes a `FractionNode` (parentheses around the operands are dropped), `^` a `SupNode`, `sqrt` a `RootNode`. That way pasted text immediately looks "pretty".

`toLinear` keeps the meaning of a row where the plain text would read differently: a chip after a lone `0b`/`0o`/`0x` is parenthesized (`0b(1)` is `0·b·1`, not a literal), and with the names of the user functions passed in, a variable of such a name before a parenthesis is written `(f)(…)` instead of the call `f(…)`. The app passes the function names when copying.

Limits of `fromLinear` (10.3): 20 000 characters and 2000 tokens (`InputTooLong`), 127 nested slots (`RecursionTooDeep`).

---

## Appendix B: Reference test cases (excerpt, binding)

The expected displays use the decimal comma and the thin-space grouping of the original German reference device; with a decimal point the comma becomes a point.

### B.1 Evaluation (DEG, format Auto)

| Input (linear) | Expected display |
|----------------|------------------|
| `0.1+0.2` | `= 0,3` |
| `1/3+1/6` | `= 0,5` |
| `1/3` | `≈ 0,333333333333`; tap → `= 1/3` (fraction) |
| `2^10` | `= 1024` |
| `2^100` | `≈ 1,2676506×10³⁰` (computed exactly, but > 15 digits → sci; `≈` because the displayed digits do not represent the value completely) |
| `-2^2` | `= −4` |
| `(-2)^2` | `= 4` |
| `1÷2x` with `x` free | function of x (`1/(2x)`) |
| `sin(30)` | `= 0,5` |
| `cos(90)` | `= 0` |
| `tan(90)` | error "tan(90°) is undefined" |
| `sin(45)` | `≈ 0,707106781187` |
| `asin(0.5)` | `= 30` |
| `sqrt(9/4)` | `= 1,5` |
| `sqrt(2)` | `≈ 1,41421356237` |
| `8^(1/3)` | `= 2` |
| `20!` | `≈ 2,432902008×10¹⁸` (19 digits > 15 → sci) |
| `3.5!` | error "! needs integers" |
| `200+10%` | `= 220` |
| `50*10%` | `= 5` |
| `1/0` | error "Division by zero" |
| `ln(0)` | domain error |
| `10^400` | `= 1×10⁴⁰⁰` (exactly rational and represented completely) |
| `e^1000` | error "Number too large" |
| `1E-7` | `= 1×10⁻⁷` |
| `123456789012` | `= 123 456 789 012` (with grouping) |
| `nCr(5,2)` | `= 10` |
| `2pi` | `≈ 6,28318530718` |

### B.2 Formatting

| Value | Mode | Display |
|-------|------|---------|
| 1234.5 | Fix 2 | `1234,50` (grouping starts at five integer digits) |
| 0.000123 | Auto | `0,000123` |
| 0.0000001234 | Auto | `1,234×10⁻⁷` |
| 12345 | Eng 3 | `12,3×10³` |
| −0.5 | Auto, fractions on | `= −1/2` (as a 2D fraction with a leading minus) |

### B.3 Parser/precedence

| Linear | AST (S-expression) |
|--------|--------------------|
| `1+2*3` | `(+ 1 (* 2 3))` |
| `2x^2` | `(*i 2 (^ x 2))` |
| `-x^2` | `(neg (^ x 2))` |
| `1/2x` | `(÷ 1 (*i 2 x))` (linear `/` is `÷`; the row that `fromLinear` builds, `\frac{1}{2x}`, parses to `(/ 1 (*i 2 x))`) |
| `1÷2x` | `(÷ 1 (*i 2 x))` |
| `3!^2` | `(^ (! 3) 2)` |
| `sin(x)^2` | `(^ (sin x) 2)` |
| `200+10%` | `(percentOf + 200 10)` |
| `f(x):=x^2` | `(defun f x (^ x 2))` |

### B.4 Editor operations

| Start | Ops | End |
|-------|-----|-----|
| `|` | `1`, `frac`, `x`, `+`, `2` | `\frac{1}{x+2|}` |
| `2x|` | `frac` | `\frac{2x}{|}` |
| `3+2x|` | `frac` | `3+\frac{2x}{|}` |
| `3+|` | `frac` | `3+\frac{|}{□}` |
| `x|` | `pow`, `2` | `x^{2|}` |
| `x^{2|}` | `right`, `+`, `1` | `x^{2}+1|` |
| `x^{2|}` | `+`, `1` | `x^{2+1|}` |
| `|` | `sq` | `\paren{|}^{2}` (placeholder base, cursor inside) |
| `\frac{1}{x}|` | `bksp` | `\frac{1}{x|}` |
| `\frac{1}{|}` | `bksp` | `\frac{1|}{□}` |
| `\frac{|1}{□}` | `bksp` | `|1` (dissolved because the denominator is empty) |
| `\frac{|1}{2}` | `bksp` | `【\frac{|1}{2}】` (marked, the cursor stays); next `bksp` → `|` |
| `\sin(|)` | `bksp` | `|` |
| `\sqrt{x|}` | `right` | `\sqrt{x}|` |
| `|` | `(`, `1`, `)`, `2` | `\paren{1}2|` |
| `1.5|` | `.` | `1.5|` (rejected) |

### B.5 Sampling/POIs

| Function | Expectation |
|----------|-------------|
| `1/x` | two polylines, no connection across x = 0 |
| `tan(x)` (RAD) | one polyline per period; no vertical lines; no zeros at poles |
| `sqrt(x)` | the polyline starts at x ∈ [0, 0.25 px] |
| `floor(x)` | interruption at every integer |
| `x^2-2` | zeros ±1.41421 (deviation < 1e-12), minimum (0, −2), y-intercept −2 |
| `x^2` | one zero (0), also a minimum |
| `x^2-2` & `2x` | intersections at x = 1 ± √3 |
| `sin(1/x)` | no crash, frame budget met |

---

## Appendix C: Glossary

| Term | Meaning |
|------|---------|
| **Expression** | A mathematical expression as an editor tree (`MathRow`) |
| **Slot** | Input field inside a structure (numerator, exponent, argument …) |
| **Structure** | Node with slots (fraction, power, root, parenthesis, function …) |
| **Commit** | Taking the input over into the history (`=`) |
| **Preview** | What follows the input while typing: the definition hint, the function card, the conversions. The value itself appears with `=` |
| **Function card** | History entry/preview of an expression with a free `x` |
| **Lens** | View of an expression: value, graph, table (later: solve) |
| **Value chip** | Atomic editor node with a full-precision value (from the graph or a constant) |
| **POI** | Point of interest: zero, extremum, intersection, y-intercept |
| **Deck** | Paginated function area of the keypad |
| **Workspace** | The entirety of all defined variables and functions |
| **Snapshot variable** | Variable that is evaluated when defined and stored as a value |
