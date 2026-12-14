# EZFeed design

Copied word for word from the plan (`docs/designs/ezfeed.md`, "Look and colour" and "Design rules"; Design T1,
DR-18), last on 11 December 2026 (DR-31: five tabs; DR-32: the time-of-day colours again, one wide picture). The
plan wins if the two ever differ: change the plan first, then copy it here.

Code: `App/Design/Theme.swift` (`Palette`, `TextRole`), `App/Design/Place.swift` (the time-of-day colours),
`App/Design/FoodPicture.swift`. See every style and colour with `tools/show-screen.sh styles`.

## Look and colour (D11, D12, DR-31)

- **Colours follow the time of day (D11, DR-19, DR-32).** Every tab and every screen has the same look; the time of day
  sets it. The owner, 11 December 2026, after a strong colour for each tab (DR-31): "a bit overboard ... go back to
  the colour system we were previously using with morning, daytime and evening". The five tabs stay.
  - **Light mode, "Daylight":** background #F4F5FA, ink #1B1E2B, secondary text #444A5E (DR-44; it was #5C6178), main button indigo #4A3AB8
    with white text. A soft glow at the top follows the time of day: apricot in the morning (#FFC48A), sky blue at
    midday (#BFDDFB), indigo in the evening (#C9C2F5).
  - **Dark mode, "Evening Kitchen":** warm charcoal #1C1A17, boxes #28241F, ink #F5F1EA, secondary #BDB4A6, main
    button saffron #F2B441 with dark text. Glows: midday #2B3138, evening #3A2F4A.
  - **The morning (04:00 to 11:00) is the same on every screen.** In dark mode the whole page is blue (page #17304C,
    glow #244970, boxes #1F3B59), with wide, soft yellow light from above (#FFCC50 through rose #F8706C, then
    nothing), its middle off the screen, 140 pt above the top edge (the owner, 11 December 2026: "put the center of the
    glow off the screen and just have the diffuse areas on it", "much wider"). Light mode has the same light in cream.
    From 10:00 to 11:00 the yellow goes first, then the blue: dim yellow over charcoal is brown.
  - **At midday and in the evening only Eat and Today have the glow** (they were the old Today). Each time of day
    blends into the next over an hour, never with a jump. Half-height sheets are one plain colour.
- **The page is a stone worktop (DR-41, 14 December 2026).** A grey photograph of pale honed stone lies over the page
  colour and its glow, as wide as the screen (`worktopStone`, a light and a dark picture; `tools/worktop/stone.swift`
  makes them). It darkens the light page and lightens the dark page, so the stone keeps the time of day's colour. Three
  grey tiles lie over it: a fine grain (repeats every 256 pt; deepest mark 5% in light mode, 3.6% in dark), small
  flecks (640 pt; 10%, 8%) and soft clouds with long thin veins (1024 pt; 7%, 5.5%). `tools/worktop/grain.py` makes
  the tiles (`worktopGrain`, `worktopFlecks`, `worktopVeins`). `WorktopStone` and `WorktopGrain`
  (`App/Design/Worktop.swift`) draw them in every `dayPage()`. Sheets, bands of buttons, the plate behind words to tap
  and the tab bar stay plain. "Increase Contrast" on: a plain page. A test reads the pictures and checks the words:
  ink 4.5 to 1 everywhere; quiet words 4.5 to 1 on the plain colour and on the stone, 3 to 1 on its worst specks.
- **Food on the worktop (DR-42).** Real-looking food, seen from above. One group in the screen's top right corner
  (behind the clock), one in the bottom left corner, both cut by the screen's edges; like lies with like, bare stone
  between. Small bits lie over the whole page at random (a fixed chance: the same each time). Morning, midday and
  evening have their own food. One window lights all of it from the top left: each large piece throws a tight shadow
  (black at 34%, blur 1.5 pt) and a long soft one to the bottom right (26%, blur 11 pt, 10 pt right, 11 pt down). Dark
  mode: each picture has its own dark-room version, and the shadows are deeper (80% and 62%); never a dimmer picture.
  Words never stand on food: a clear space opens in the small bits round each line of words on the page, and a plate in
  the page's colour comes under words that cross a large piece. Pictures: "lay-<time>-top", "lay-<time>-corner",
  "lay-<time>-crumbs-1" to "-8" in `Assets.xcassets`, at 3x, about 10 pt for each centimetre of food
  (`tools/worktop/README.md`). `Strewn` and `FoodOnStone` (`App/Design/Worktop.swift`). No picture, no food: never an
  emoji. "Increase Contrast" on: no food.
- **Boxes are frosted glass (DR-44).** The system's thinnest glass with the box's colour over it at 75%
  (`BoxBack.strength`): the stone and the food show through a little, out of focus. Every box
  (`surface()`) and every row of a system list (`boxRow()`). The plate behind words to tap in a box keeps the box's
  plain colour (`pillBack`). Small round buttons and text fields stay plain. "Reduce Transparency" or "Increase
  Contrast" on: a plain box. A test checks the words in a box (ink, quiet, caution, "tap here") with the darkest and
  the lightest food behind it: 4.5 to 1. For this, quiet words in a box are #444A5E in light mode.
- **No band behind pinned buttons (DR-45).** Buttons pinned under a page (`pinnedBottom()`, or a bar in
  `safeAreaInset(edge: .bottom)`) have no back. The rows of the page fade out above them (`fadesAtFoot()`; a
  `PageColumn` does it by itself), and at the screen's bottom edge when nothing is pinned. Never put `.background(.page)`
  behind a pinned bar: on the open phone its edge is a hard line across the stone. Mark the pinned buttons with
  `pinnedBand()`: the corner's food then lies above them, and no small bit lies under them.
- **Appearance (DR-46).** Me > Settings: "Auto", "Light" or "Dark" (`Appearance`, kept on the phone with
  `@AppStorage`). `RootView` sets it for the whole app. Never read the phone's own setting to pick a colour: read
  `colorScheme`, which follows the choice.
- **A plain food on Eat's card (DR-43):** its kind's picture on a plate ("plate-<kind>", about twenty kinds,
  `FoodPicture.plates`), else the emoji on its tint. Not made yet on 14 December 2026.
- **Pictures of food (DR-31)** replace the letters in the small squares: an emoji on a soft tint. The app picks it from
  the food's name, else from its group in the UK food table. A recipe with its own photo shows the photo. Eat's card
  and the new recipes' cards have one picture across their width (the owner, 11 December 2026: "just the one image
  stretched across the width of the card"): the recipe's own photo from its page, else the food's picture.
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
- **Each nutrient keeps one colour family in both modes:** calories coral (#E0522D light, #F4876A dark), protein
  blue (#1F6FC5, #8DB6FF; DR-20, was indigo), fibre leaf green (#2F9E44, #8FD19B). Indigo #4A3AB8 (saffron #F2B441 in
  dark mode) means "tap here" only: main buttons, "Ate it" and the chosen tab (DR-20). Colour never carries meaning
  alone: every ring and bar also has a label and a number.
- **Contrast:** words on the page and in a box pass WCAG 4.5:1, big words and graphics 3:1, in both modes, at every
  time of day; a test checks every pair (`AppTests/PlaceTests.swift`). On the morning light a warning or a link has a
  small plate behind it. The glow's readability was judged on the phone (DR-19). `followsTheDay` in `RootView` sets
  the colours once; a screen uses `.dayPage()`, `.surface()` or `.box`, and `.quiet`, never `Palette.background`,
  `surface` or `secondary` (a test checks it).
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

**Depth:** light mode: boxes and list surfaces are white frosted glass (DR-44) with a 1 pt edge in #E3E5EE and a soft
offset shadow (y 2 pt, blur 8 pt, ink at 6%), so they stay distinct without relying on the shadow alone. Dark mode:
#28241F glass on #1C1A17 (blue in the morning), no shadow. No other shadows or blur, except the system's own glass on
the tab bubble and the shadows under the food on the worktop (DR-42).

**Colour tokens** (values from D11, DR-9; DR-32)

| Token | Light (Daylight) | Dark (Evening Kitchen) |
|---|---|---|
| `background` | #F4F5FA | #1C1A17 |
| `surface` (boxes, list surfaces) | #FFFFFF | #28241F |
| `ink` | #1B1E2B | #F5F1EA |
| `secondary` (quiet words in a box, DR-44: stronger, because a box is frosted glass) | #444A5E | #BDB4A6 |
| `skyQuiet` (quiet words on the page, DR-41: stronger, because the page is stone) | #3A3F52 | #D6CFC3 |
| `edge` | #E3E5EE | none |
| `action` (main buttons, Ate it, chosen tab) | #4A3AB8 | #F2B441 |
| `link` (words to tap: "Swap", "Save") | #4A3AB8 | #F2B441 |
| `pill` (behind those words) | #F1EFF9 | white at 8% |
| `track` (the empty part of a ring or bar) | ink at 10% | white at 18% |
| `calories` | #E0522D | #F4876A |
| `protein` | #1F6FC5 (DR-20) | #8DB6FF (DR-20) |
| `fibre` | #2F9E44 | #8FD19B |
| `warning` (on `warningFill` where it stands on the page) | #B3261E on #FDE7E5 | #FF5C5C on #4A1212 |
| `caution` on `cautionFill` ("unclear", "Not checked yet") | #8A5200 on #FFF1D6 | #F2C46B on #3A2E16 |
| glow (morning, midday, evening) | #FFC48A, #BFDDFB, #C9C2F5 | morning #244970, #2B3138, #3A2F4A |
| Every screen in the morning: page, boxes, quiet text in boxes, quiet text on the page, yellow light, rose it fades through | #F4F5FA, #FFFFFF, #444A5E, #3A3F52, #FFF6E8, #FFC48A | #17304C, #1F3B59, #E4E8ED, #FFFFFF, #FFCC50, #F8706C |

**Shared parts**

1. **Eat's card (DR-31, DR-32):** a box in the middle of the page: one picture across its top (150 pt high), the food's
   name, a quiet line for what goes with it, "459 kcal · 23 g protein"; "Ate it" (filled) and "Something else"
   (outlined).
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
9. **Pinned bottom buttons ("Log food", "Add to this week"):** 8 pt above and below. Nothing is behind them (DR-45):
   the stone shows there, and the page's rows fade out over the 28 pt above them, so no row shows through.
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
