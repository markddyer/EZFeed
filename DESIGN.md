# EZFeed design

Copied word for word from the plan (`docs/designs/ezfeed.md`, "Look and colour" and "Design rules"; Design T1,
DR-18) on 8 December 2026. The plan wins if the two ever differ: change the plan first, then copy it here.

One token comes from D11's words, not the token table: `onAction`, the text on an `action` button (white #FFFFFF in
light mode, #1C1A17 in dark mode: "white text" and "dark text"). Code: `App/Design/Theme.swift` (`Palette`,
`TextRole`). See every style and colour with `tools/show-screen.sh styles`.

## Look and colour (D11, D12)

- **Light mode, "Daylight":** background #F4F5FA, ink #1B1E2B, secondary text #5C6178, main button indigo #4A3AB8
  with white text. The top of Today is a soft glow whose colours follow the time of day: apricot in the morning
  (#FFC48A), sky blue at midday (#BFDDFB), indigo in the evening. Fonts (DR-16): **Bricolage Grotesque** (Google Fonts, SIL Open Font Licence, bundled as a
  font file), bold, only for page titles, section titles and the answer line on the "What do I eat now?" card;
  Apple's **SF Pro** for everything else, with fixed-width digits (`.monospacedDigit()`) for every number. Every size
  scales with Dynamic Type (`relativeTo:` a text style), as in Little Log. Inspired by Tide Guide (Apple
  Design Award 2026, Visuals and Graphics), where colour carries meaning.
- **Dark mode, "Evening Kitchen" colours:** warm charcoal #1C1A17, cards #28241F, ink #F5F1EA, secondary #BDB4A6,
  main button saffron #F2B441 with dark text. Same layout as light mode.
- **Movement (DR-17, the owner's own answer: "as much movement as possible ... all movement should be smooth ...
  and should look like a professional application"):** the app feels alive, and every movement is smooth.
  - **Style:** spring animations with no bounce (SwiftUI `.smooth` for layout, `.snappy` for taps), 0.25 to 0.5 s,
    running at the display's 120 Hz. No bounce, no wobble, no movement that delays a tap.
  - **Numbers and rings:** fill from 0 when a screen appears and count up or down to a new value after any log
    (`.contentTransition(.numericText())`; rings animate their stroke).
  - **The answer card:** a new idea slides in from the right as the old one fades out; "Something else" moves to the
    next idea the same way.
  - **Logging:** the eaten plan row moves into the "eaten" line (matched movement), the "Logged · Undo" bar slides up,
    and a light haptic tap confirms it (`.sensoryFeedback(.success)`).
  - **Lists:** rows that appear, disappear or reorder animate in place; section titles fade and settle as they scroll
    in (`.scrollTransition`).
  - **Screens:** a recipe or food opens from its row with Apple's zoom transition (`.navigationTransition(.zoom)`),
    its photo growing from the thumbnail; sheets use the system's own movement.
  - **The glow:** the time-of-day glow drifts slowly and continuously (a slow `MeshGradient`), and blends from one
    time of day to the next over minutes, never with a jump.
  - **Busy states:** recipe copy steps tick off with SF Symbols effects; places that wait for data show a soft
    shimmer of the layout to come, never a bare spinner.
  - **Warnings:** a limit passing (DR-9) pulses its bar once; nothing flashes or repeats.
  - **Fold and unfold:** the layout change between one and two columns animates.
  - **Reduce Motion on:** slides, zooms, drift and pulses become short fades; numbers change in place (Apple's
    accessibility setting always wins).
- **Lists, not stacked boxes (DR-15):** rows of the same kind (Today's plan, Logged today, the Week's days, My foods,
  Recipes, the shopping list) sit in one shared surface as a list with thin dividers, not one box per row. Only two
  things get their own box: the "What do I eat now?" card and "Nutrients today".
- **Each nutrient keeps one colour family in both modes:** calories coral (#E0522D light, #F4876A dark), protein
  blue (#1F6FC5, #8DB6FF; DR-20, was indigo), fibre leaf green (#2F9E44, #8FD19B). Indigo #4A3AB8 means "tap
  here" only: main buttons, "Ate it" and the chosen tab (DR-20). Colour never carries meaning alone: every ring and
  bar also has a label and a number.
- **Contrast:** on the plain backgrounds every text colour pair passes WCAG 4.5:1 and colours used only for graphics
  pass 3:1 (checked 8 December 2026). **On the time-of-day glow some pairs fail** (measured by the design review,
  8 December 2026): on the full apricot glow #FFC48A, secondary text #5C6178 is 3.93:1, calories coral 2.50:1 and
  fibre green 2.22:1; on the midday sky #BFDDFB secondary text is 4.35:1. **The owner's decision (DR-19): build the
  glow as designed, judge readability on the phone, and adjust colours or glow strength on the fly if anything is
  hard to read.** Starting values for the glow colours the plan had not set: evening #C9C2F5; dark mode morning
  #3D2E24, midday #2B3138, evening #3A2F4A (ink and secondary text pass 6:1 or better on each dark glow). **The dark
  morning changed on 11 December 2026** (the owner: "that brown does not look like morning at all"; a dark apricot is
  brown): the whole page is blue (page #17304C, glow #244970, boxes #1F3B59), with wide, soft yellow light from above
  (#FFCC50 through rose #F8706C, then nothing). The middle of the light is off the screen, 140 pt above the top edge;
  the light fills the width of the page and fades out behind the first box (the owner: "put the center of the glow off
  the screen and just have the diffuse areas on it", "much wider", "not just a small strip of yellow at the top").
  Refused before that: a thin sunrise at the top edge, a round sun, a soft glow with its middle on the screen, and a
  narrow light from above. The rose is bright, as in a sunrise: yellow straight into blue turns green, and through a
  dull rose, or over charcoal, it turns brown; so from 10:00 to 11:00 the yellow goes first, then the blue. Quiet text
  is #E4E8ED in the boxes and white on the page, with a soft blue shade behind the greeting. Light mode has the same
  light in cream. Measured on the closed Duo at 08:30, beside the words: title 3.0:1 or better (large text), greeting
  line 4.2 to 6.2:1, the end of the longest date ("Wednesday 30 September") 3.8 to 5.1:1, other words on the page 4.9:1
  or better; the calories bar is 2.6:1 (its number is above it). The owner on the phone: "The home screen is the correct
  color"; the other screens had kept the charcoal, so **in the morning every screen has the same page, boxes and quiet
  text** (`followsTheDay` in `RootView` sets them once; a screen uses `.dayPage()`, `.surface()` or `.box`, and
  `.quiet`, never `Palette.background`, `surface` or `secondary`: a test checks it). Half-height sheets are plain blue:
  the light comes from above the screen, not from its middle. A warning or a link on the light has a small blue plate
  behind it (red and gold cannot be read on yellow). Small page titles ("Shopping list") are 4.0:1 or better. At
  midday and in the evening only Today has a glow, as before.
- **One surface, edge to edge (D12):** the background and glow run the full width of both screens, under the system's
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
| Page title ("Today", "Week", "Food", "Me"; owner, 9 Dec 2026, replaces the upper-case greeting line) | Bricolage Grotesque | 32 pt bold | `.largeTitle` |
| Page line under the title (greeting and date, "No plan yet.", "11 foods", "Logged days: 6 of 10") | SF Pro | 15 pt regular, `secondary` | `.subheadline` |
| Section title ("Today's plan", "Recent") | Bricolage Grotesque | 20 pt bold | `.title3` |
| Answer line on the "What do I eat now?" card | Bricolage Grotesque | 22 pt bold | `.title2` |
| Slim numbers line; row titles; buttons | SF Pro | 17 pt semibold | `.headline` |
| Body | SF Pro | 17 pt regular | `.body` |
| Row detail, chips | SF Pro | 15 pt regular / medium | `.subheadline` |
| Small labels | SF Pro | 13 pt regular | `.footnote` |
| Ring centre number (open screen) | SF Pro | 22 pt bold | `.title2` |

Every number uses fixed-width digits. Leading alignment everywhere; only labels inside buttons are centred.

**Spacing:** each tab starts 32 pt below the top (the closed Duo has no top safe area: the clock is in the side
column; owner, 9 Dec 2026); 16 pt side margins inside the content area (382 pt closed); 12 pt between groups; 8 pt
inside a group;
list rows at least 56 pt tall.

**Corners:** boxes and list surfaces 22 pt; buttons 14 pt; chips and the Logged bar fully round; thumbnails 10 pt;
sheets use the system's shape.

**Depth:** light mode: the two boxes (DR-15) and the list surfaces are white with a 1 pt edge in #E3E5EE and a soft
offset shadow (y 2 pt, blur 8 pt, ink at 6%), so they stay distinct without relying on the shadow alone. Dark mode:
#28241F on #1C1A17, no shadow. No other shadows, glows or blur, except the system's own glass on the tab bubble.

**Colour tokens** (values from D11, DR-9)

| Token | Light (Daylight) | Dark (Evening Kitchen) |
|---|---|---|
| `background` | #F4F5FA | #1C1A17 |
| `surface` (boxes, list surfaces) | #FFFFFF | #28241F |
| `ink` | #1B1E2B | #F5F1EA |
| `secondary` | #5C6178 | #BDB4A6 |
| `edge` | #E3E5EE | none |
| `action` (main buttons, Ate it, chosen tab) | #4A3AB8 | #F2B441 |
| `calories` | #E0522D | #F4876A |
| `protein` | #1F6FC5 (DR-20) | #8DB6FF (DR-20) |
| `fibre` | #2F9E44 | #8FD19B |
| `warning` | #B3261E | #FF5C5C |
| `caution` ("unclear", "Not checked yet"; from the approved mockups) | #8A5200 on #FFF1D6 | #F2C46B on #3A2E16 |
| glow (morning, midday, evening) | #FFC48A, #BFDDFB, #C9C2F5 (DR-19: judged on the phone) | morning #244970 (owner, 11 December 2026), #2B3138, #3A2F4A |
| Every screen in the morning: page, boxes, quiet text in boxes, quiet text on the page, yellow light, rose it fades through | #F4F5FA, #FFFFFF, #5C6178, #5C6178, #FFF6E8, #FFC48A | #17304C, #1F3B59, #E4E8ED, #FFFFFF, #FFCC50, #F8706C |

**Shared parts**

1. **Answer card:** a box; small heading "What do I eat now?"; the answer line; one detail line (minutes, washing up,
   what it adds); "Ate it" (filled, `action`) and "Something else" (outlined); "Ideas from my fridge" as a text link.
   On the open screen and in the laptop pose the link is a third outlined button, "Fridge", in the same row (approved
   panels 3 and 7); with text too big for three buttons it goes back under the other two.
2. **List row:** 36 pt thumbnail, title, detail line, and at the trailing edge an outlined "Ate it" capsule (to eat)
   or a tick with secondary-colour text (eaten).
3. **Recent chip:** capsule with a 28 pt thumbnail, name and amount; the row scrolls sideways.
4. **Check and log sheet:** a half-height sheet (DR-7): name and source, amount buttons, what it adds, time, and a
   full-width "Log it" (or "Save" and "Delete", DR-13).
5. **Logged bar:** a capsule above the bottom buttons, `ink` background in light mode and `surface` in dark, with
   "Undo" and "Change amount"; 5 seconds. 15 pt semibold; the food's short name ("Spinach 90 g"), at most two lines,
   a long name cut in its middle so the amount always shows; the two buttons never wrap.
6. **Ring (open screen):** 96 pt across, 10 pt stroke, its track the same colour at 15%, the number in the centre and
   the label with its target under it ("48 of 50 g protein", DR-27). Closed screen: the slim numbers line instead (DR-1).
   In the laptop pose "Low today" and the warnings stand beside the rings, so the card stays whole above the fold.
7. **Warning bar:** label, value ("6.4 g of 6 g") and bar, all in `warning` with a warning symbol once a limit passes
   (DR-9).
8. **Week bars (open Today, approved panel 3):** a list surface with seven upright bars: the day's name (today in
   `action`), the bar, the percent, or a dash for a day with nothing logged or planned. A bar opens its day. At the
   accessibility sizes they are rows.
9. **Bottom buttons ("Type it", "Scan"):** they stand on the page colour, 8 pt above and below, so no row shows
   beside or under them. The Recent row is cut at the column's edge, never under the tab bar or in the fold.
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
items stack and nothing is ever cut off: the slim numbers line becomes one line per nutrient; the Recent row becomes
a short vertical list (the first 5, then "More"); "Ate it" and "Something else" stack; "Type it" and "Scan" stack;
on the open screen the rings become labelled number rows. The page scrolls instead of truncating. Text is never
capped.

**Accessibility rules (DR-23): not set for now (the owner: "We don't need to worry about accessibility for now. I
have no special needs.").** No VoiceOver labels, 44 pt tap-area minimum or Reduce Transparency rule is required in
the first version. Two related rules stay because they were approved on their own: Reduce Motion wins (DR-17) and
large text stacks (DR-22). Colour never carries meaning alone (Look and colour) also stays.
