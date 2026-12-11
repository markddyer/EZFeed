# EZFeed design

Copied word for word from the plan (`docs/designs/ezfeed.md`, "Look and colour" and "Design rules"; Design T1,
DR-18), last on 11 December 2026 (DR-31: five tabs, a colour for each). The plan wins if the two ever differ: change the
plan first, then copy it here.

Code: `App/Design/Theme.swift` (`Palette`, `TextRole`), `App/Design/Place.swift` (each tab's colours),
`App/Design/FoodPicture.swift`. See every style and colour with `tools/show-screen.sh styles`.

## Look and colour (D11, D12, DR-31)

- **A colour for every tab (DR-31, the owner, 11 December 2026, choice A: "not really colourful enough ... everything
  else is very similar").** Each tab has its own strong colour, so one look says where you are: Eat blue, Today violet,
  Plan teal, Shopping green, Recipes pink, Me slate. The colour runs down the page from bright to deep, and every page
  and sheet opened from a tab keeps that tab's colour. It replaces the two plain looks (light "Daylight" #F4F5FA, dark
  "Evening Kitchen" charcoal) and the time-of-day page on every screen.

  | Place | Dark: top, then page | Light: top, then page |
  |---|---|---|
  | Eat | #2263A0, #143A66 | #8CCBFA, #E3F1FD |
  | Today | #6440CF, #2B1B66 | #BBA8FF, #EEE9FF |
  | Plan | #096971, #0A3E4A | #7ADCE0, #DDF4F4 |
  | Shopping | #196E3A, #10432A | #8FE0A8, #E0F5E6 |
  | Recipes | #B42364, #571241 | #FF9FCA, #FFE6F0 |
  | Me | #4B5B81, #222C45 | #B5C3E4, #E9EDF6 |

- **The morning light stays on Eat only.** Wide, soft yellow light from above (#FFCC50 through rose #F8706C, then
  nothing; in light mode the same light in cream), its middle off the screen, 140 pt above the top edge (the owner, 11
  December 2026: "put the center of the glow off the screen and just have the diffuse areas on it", "much wider"). It
  shows from 04:00, fades from 16:00 to 17:00, and the evening is plain blue. Half-height sheets are one plain colour: the
  light comes from above the screen, not from a sheet's middle.
- **Pictures of food (DR-31)** replace the letters in the small squares: an emoji on a soft tint. The app picks it from
  the food's name, else from its group in the UK food table. A recipe with its own photo shows the photo.
- **Fonts (DR-16):** **Bricolage Grotesque** (Google Fonts, SIL Open Font Licence, bundled as a font file), bold, only
  for page titles, section titles and the food's name on Eat's card; Apple's **SF Pro** for everything else, with
  fixed-width digits (`.monospacedDigit()`) for every number. Every size scales with Dynamic Type (`relativeTo:` a text
  style), as in Little Log. Inspired by Tide Guide (Apple Design Award 2026, Visuals and Graphics), where colour carries
  meaning.
- **Movement (DR-17, the owner's own answer: "as much movement as possible ... all movement should be smooth ...
  and should look like a professional application"):** the app feels alive, and every movement is smooth.
  - **Style:** spring animations with no bounce (SwiftUI `.smooth` for layout, `.snappy` for taps), 0.25 to 0.5 s,
    running at the display's 120 Hz. No bounce, no wobble, no movement that delays a tap.
  - **Numbers and rings:** fill from 0 when a screen appears and count up or down to a new value after any log
    (`.contentTransition(.numericText())`; rings animate their stroke).
  - **Eat's card:** a new meal or idea slides in from the right as the old one fades out (DR-31: "Something else" opens
    a sheet).
  - **Logging:** the "Logged · Undo" bar slides up, and a light haptic tap confirms it (`.sensoryFeedback(.success)`).
  - **Lists:** rows that appear, disappear or reorder animate in place; section titles fade and settle as they scroll
    in (`.scrollTransition`).
  - **Screens:** a recipe or food opens from its row with Apple's zoom transition (`.navigationTransition(.zoom)`),
    its photo growing from the thumbnail; sheets use the system's own movement.
  - **The light on Eat** drifts slowly and continuously, and fades away in the afternoon, never with a jump.
  - **Busy states:** recipe copy steps tick off with SF Symbols effects; places that wait for data show a soft
    shimmer of the layout to come, never a bare spinner.
  - **Warnings:** a limit passing (DR-9) pulses its bar once; nothing flashes or repeats.
  - **Fold and unfold:** the layout change between one and two columns animates.
  - **Reduce Motion on:** slides, zooms, drift and pulses become short fades; numbers change in place (Apple's
    accessibility setting always wins).
- **Lists, not stacked boxes (DR-15):** rows of the same kind (Eaten, a day's meals, My foods, My recipes, the shopping
  list) sit in one shared surface as a list with thin dividers, not one box per row. Only Eat's card and the new recipes'
  big cards get their own box.
- **Each nutrient keeps one colour family in both modes:** calories coral (#E0522D light, #FF8F6E dark), protein
  blue (#1F6FC5, #8CC4FF; DR-20, was indigo), fibre leaf green (#2F9E44, #8FE39B). One colour means "tap here" only
  (DR-20, DR-31): indigo #4A3AB8 in light mode, yellow #FFC94D in dark mode (the chosen tab too;
  in light mode it has its own tab's deep colour). Colour never carries meaning alone: every ring
  and bar also has a label and a number.
- **Contrast:** words on a page or in a box pass WCAG 4.5:1, big words and graphics 3:1, in both modes, measured on real
  screenshots (DR-31). Warning red cannot be read on the strong colours, so a warning stands on its own plate
  (`warningFill`), as "unclear" does (`cautionFill`). A screen never names a page or box colour itself: it uses
  `.placePage()`, `.surface()` or `.box`, and `.quiet`; `.place(...)` on the tab sets them once (a test checks it).
- **One surface, edge to edge (D12):** the page colour runs the full width of both screens, under the system's
  vertical bar and across the fold. Scrolling content stays inside the safe area (382 pt wide closed), so nothing sits
  under a button; this is Apple's "full-width background with inset content" pattern
  (`~/.claude/reference/iphone-duo.md`, section 3a). There is no divider line, no second background colour and no
  hand-built strip on the right. With Reduce Transparency on, iOS may draw its own background behind the bar; check
  this on the phone.

## Design rules (DR-18; build step 1 copies this into DESIGN.md in Little Log's format)

Every screen follows these. Sizes are at the default text size; all text scales with Dynamic Type through the named
text style. Items marked "pending" wait for a later design decision in this review.

**Type** (fonts: DR-16)

| Use | Font | Size and weight | Text style |
|---|---|---|---|
| Page title ("Eat now", "Today", "Plan", "Shopping", "Recipes", "Me") | Bricolage Grotesque | 34 pt bold | `.largeTitle` |
| Page line under the title (the meal, the date, "11 to buy", "Logged days: 6 of 10") | SF Pro | 15 pt regular, `secondary` | `.subheadline` |
| Food's name on Eat's card (DR-31) | Bricolage Grotesque | 30 pt bold | `.largeTitle` |
| Section title ("Eaten", "My recipes") | Bricolage Grotesque | 20 pt bold | `.title3` |
| Answer line on a sheet | Bricolage Grotesque | 22 pt bold | `.title2` |
| Row titles; buttons | SF Pro | 17 pt semibold | `.headline` |
| Body | SF Pro | 17 pt regular | `.body` |
| Row detail, chips | SF Pro | 15 pt regular / medium | `.subheadline` |
| Small labels | SF Pro | 13 pt regular | `.footnote` |
| Ring centre number | SF Pro | 22 pt bold | `.title2` |

Every number uses fixed-width digits. Leading alignment everywhere; only labels inside buttons are centred.

**Spacing:** each tab starts 32 pt below the top (the closed Duo has no top safe area: the clock is in the side
column; owner, 9 Dec 2026); 16 pt side margins inside the content area (382 pt closed); 12 pt between groups; 8 pt
inside a group;
list rows at least 56 pt tall.

**Corners:** boxes and list surfaces 22 pt; buttons 16 pt (54 pt high); chips and the Logged bar fully round; food
pictures a third of their size;
sheets use the system's shape.

**Depth:** light mode: boxes are white with a 1 pt edge in #E3E5EE and a soft offset shadow (y 2 pt, blur 8 pt, ink at
6%), so they stay distinct without relying on the shadow alone. Dark mode: a box is white at 12% over the page colour,
no shadow. No other shadows, glows or blur, except the system's own glass on the tab bubble.

**Colour tokens** (DR-31; each tab's own colours are in "Look and colour")

| Token | Light | Dark |
|---|---|---|
| `surface` (boxes, list surfaces) | #FFFFFF | white at 12% |
| `ink` | #1B1E2B | #FFFFFF |
| `secondary` | #3F4558 | white at 95% |
| `edge` (thin lines) | #E3E5EE | white at 18% |
| `action` (filled buttons, the chosen day) | #4A3AB8 | #FFC94D |
| `onAction` (words on it) | #FFFFFF | #1E1A10 |
| `link` (words to tap: "Swap", "Ate it") | #4A3AB8 | #FFDD85 |
| `pill` (behind those words) | #F1EFF9 | black at 26% |
| `track` (the empty part of a ring or bar) | ink at 10% | white at 18% |
| `calories` | #E0522D | #FF8F6E |
| `protein` | #1F6FC5 (DR-20) | #8CC4FF |
| `fibre` | #2F9E44 | #8FE39B |
| `warning` on `warningFill` | #B3261E on #FDE7E5 | #FFB4AB on #4A1212 |
| `caution` on `cautionFill` ("unclear", "Not checked yet") | #8A5200 on #FFF1D6 | #F2C46B on #3A2E16 |

**Shared parts**

1. **Eat's card (DR-31):** a box in the middle of the page: one or two food pictures 92 pt, the food's name, a quiet line
   for what goes with it, "459 kcal · 23 g protein"; "Ate it" (filled) and "Something else" (outlined).
2. **List row:** 42 pt food picture, title, detail line, and at the trailing edge a capsule ("Swap", "Ate it") or a green
   tick (eaten).
3. **Big tile (DR-31):** 104 pt high, a strong colour with a white picture and one or two white words ("Type it", "Scan",
   "Ideas from my fridge").
4. **Check and log sheet:** a half-height sheet (DR-7): name and source, amount buttons, what it adds, time, and a
   full-width "Log it" (or "Save" and "Delete", DR-13).
5. **Logged bar:** a capsule above the bottom buttons with "Undo" and "Change amount"; 5 seconds. 15 pt semibold; the
   food's short name ("Spinach 90 g"), at most two lines, a long name cut in its middle so the amount always shows; the
   two buttons never wrap. A solid fill, so nothing shows through it.
6. **Ring (DR-31: on the closed screen too):** 104 pt across, 13 pt stroke, its track in `track`, the number in the centre
   and the label with its target under it ("48 of 50 g protein", DR-27). In light mode the rings stand in a white box.
7. **Warning bar:** label, value ("6.4 g of 6 g") and bar, all in `warning` with a warning symbol once a limit passes
   (DR-9).
8. **Day circles (Plan, DR-31):** 46 pt, a 4.5 pt ring that fills with how close the day is to its targets, the date
   inside and the day's letter under it; the chosen day is filled with `action`. At the accessibility sizes they scroll sideways.
9. **Pinned bottom buttons ("Log food", "Add to this week"):** 8 pt above and below; the page behind them fades into the
   page colour, so no row shows through.
10. **Search field:** its hint is in `secondary` (`prompt: .quiet(...)`), not the system's paler grey.

**Movement:** DR-17.

**Words (DR-30, the owner's rule, 8 December 2026: "all explainer text throughout the app is kept to a minimum ...
if something does need explaining, explain it in as few words as possible"):**

- As few words as possible. A message is one line: aim for 5 words, never more than 8.
- No explainer text: no paragraphs, tips, intros, "how it works" screens or coach marks. Labels and numbers, not
  sentences.
- No filler: no "please", "you can", "right now", "this month's"; no reason nobody asked for; never the same thing
  twice on one screen.
- Only words that change what the owner does, or keep them safe ("Nothing deleted", a safe-time warning).
- If something must be explained, a short line behind a tap, at most 2 lines.
- Buttons 1 to 3 words. A notification is one line. Apple's permission text (Camera, Health) is one short sentence.
- The words in this plan follow this rule. Where an approved mockup shows longer text, this rule wins.
- Check: an app test fails on any screen text over 8 words, unless it is on the test's short allowed list (Design T17).

**Large text (DR-22):** at the accessibility text sizes (`dynamicTypeSize.isAccessibilitySize`), side-by-side
items stack and nothing is ever cut off: the rings become labelled number rows; "Ate it" and "Something else" stack;
"Type it" and "Scan" stack; a row's button goes under its words. The page scrolls instead of truncating. Text is never
capped.

**Accessibility rules (DR-23): not set for now (the owner: "We don't need to worry about accessibility for now. I
have no special needs.").** No VoiceOver labels, 44 pt tap-area minimum or Reduce Transparency rule is required in
the first version. Two related rules stay because they were approved on their own: Reduce Motion wins (DR-17) and
large text stacks (DR-22). Colour never carries meaning alone (Look and colour) also stays.
