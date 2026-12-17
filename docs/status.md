# EZFeed build status

Newest first. Each entry: what was built, how it was checked, what is left.

## 16 December 2026: two machines for the online app tests, one second try for a tap test (DX20)

GitHub's app tests failed on 14 December with nothing wrong in the app. GitHub's machine stopped for about 3 minutes
in the middle of one tap test, and then the run reached its 35 minutes. A good run already needed about 32.

Built:
- Two machines share the app tests, about 20 minutes each (an estimate from the last run). No test was left out.
- `tools/ci/tap-tests.py`: a tap test with no pass gets one second try, and the run's page shows a warning with its
  name. Xcode's own second try leaves out a test that went over its time. The app tests get no second try.

Checked: with made-up tests that fail once, freeze once and always fail, the first two pass on the second try and the
third fails the run. The full tests pass with the new steps (core 278; app 223 in 30 suites, 2 skipped; 28 tap-through
tests, 13 + 15, no second try), and EZFeed builds. The app's code did not change.

Not checked: the run on GitHub.

## 14 December 2026, evening: no band behind pinned buttons (DR-45), light or dark (DR-46)

The owner looked at the build on the phone and asked for two changes. On the open phone the plain band behind "Log
food" ended in the middle of the screen as a hard line. And the owner wants to choose light or dark.

Built:
- **No band (DR-45).** Buttons pinned at the bottom of a page have nothing behind them: the stone shows there. The
  page's rows fade out over the 28 points above the buttons, and at the screen's bottom edge when nothing is pinned
  (`FootFade`, `fadesAtFoot()`). This is on every screen and sheet: 8 bars lost their band. The corner's food lies
  above the pinned buttons, no small bit lies under them, and a word's plate fades with its word.
- **Light or dark (DR-46).** Me > Settings > "Appearance": "Auto" (the start), "Light", "Dark". The phone keeps the
  choice; the stored data did not change. The share sheet still follows the phone.

Checked: the full tests pass (core 278; app 223 in 30 suites; 28 tap-through tests). By eye in the simulator: the five
tabs, a recipe's page and two sheets, phone closed and open, light and dark, and very large text. "Dark", "Light" and
"Auto" each change the whole app.

Not checked: how smooth the scroll is on the phone. Each scrolling page is now drawn through a mask, which costs a
little; the simulator cannot show this (`docs/phone-checks.md`).

On the owner's Duo (EZFeed Dev) since 14 December 2026, 18:20: build `b1ffd17`. It started, the log said
`ai: attest ok`, and it kept running. The owner looked at it on the phone the same evening and said it looks right. The two checks in
`docs/phone-checks.md` (DR-45, DR-46) stay open: he did not say which parts he tried.

On GitHub since 14 December 2026, late evening (the owner's yes): the branch `focused-screens`, pull request 2, with
all the work up to here. Before the send: no secrets in the 25 new commits (gitleaks), no place or camera data in the
new pictures, and no file on the accuracy test's list changed after its baseline. GitHub's tests were running when
this was written. The pull request is not merged.

## 14 December 2026: the review's changes, R1 to R26

The owner read the app review (`docs/reviews/2026-12-14-app-review.md`) and chose: BBC Good Food A (the phone finds
the ideas), the lazy score B, the look B with real-looking pictures and a worktop with texture, and "build all of it".
The rules are in the plan: "Changes after the owner's review (14 December 2026)".

Built:
- **BBC Good Food (N17, E62).** Once in each hunt week the phone reads three BBC Good Food list pages and keeps the
  easiest 3 ideas. No AI, no cost, nothing about the owner sent. Me > Weekly recipes has a "BBC Good Food" switch. The
  hunt gives at most 3 ideas from one site (`tools/hunt/hunt.py update` done: agent version 6). A page of many recipes
  says "No recipe on this page." and makes no AI call.
- **The lazy score (N18, DR-35, E63).** Tonight's work: the minutes, the washing up, the ingredients, plus 1 when one
  cook gives several meals. Saved recipes got it at once. "My recipes" has a sort: Newest, Laziest, Quickest. A
  recipe's page shows what makes its score.
- **Amounts (N19 to N21, DR-36, DR-37).** The phone, not the AI, gives the amount when the page gives none (oil, salt),
  the weight of a counted food (an onion, an egg), and when to drain. A row says why its weight differs: "drained",
  "peeled", "cube". A recipe is logged in servings, not grams.
- **Screens (DR-38 to DR-40).** A recipe's page starts with its ingredients and method; open, they sit side by side.
  "My foods" is on Recipes. "Food rules" (Never, Not keen on) is in Me. Today's arrows show the 6 days before; Plan's
  "Last week" is gone. "Log food" has a search box.
- **The look (DR-41 to DR-44).** A stone worktop under every page: a photograph of stone and three faint tiles.
  Real-looking food lies on it (DR-42, built 14 December 2026 after four trials that the owner judged by eye): a group
  in the screen's top right corner, a group in the bottom left corner, and small bits at random, for morning, midday
  and evening. One window lights it from the top left; the dark page has dark-room pictures with deep shadows. Words
  never stand on food. Boxes are frosted glass (DR-44, the owner's request of the same day): the stone shows through
  a little, out of focus. The owner saw 85% and 70% side by side and chose the more see-through one; the app has the
  box's colour at 75%, the most that keeps the "tap here" words in a box at 4.5 to 1 with food behind. Quiet words
  are a little darker in light mode: #3A3F52 on the page, #444A5E in a box (was #5C6178). Eat's plates (DR-43) are
  not made yet.
- **Tools (DX19).** The online tests run once for each push. The tap test that failed now and then (undo after a swipe)
  passed 5 of 5. The screenshot tool waits for a still screen, and says `SHOW_SCREEN_CLOSED` when the Duo is closed.

The paid accuracy test, 4 runs, US$1.44 in all (the owner's yes: "Go ahead with the paid tests when you need to"):
- Run 10 passed its figures, but by eye two weights were wrong. "100g green beans" was counted as 250 g (the
  dried-beans yield). The pinch in "salt and freshly ground black pepper" lost 15% as a trimmed pepper. Both fixed.
- Run 11: "300 g pack extra fine beans" got no food: the line was still weighed "dry" for its short list. Fixed.
- Run 12 passed, figures and by eye. Then one hint to the AI still said a board counts as washing up; fixed.
- Run 13 passed, figures and by eye. It is the baseline: `0b682d4` (`docs/eval.md`).

Checked on the final code (`0b682d4`):
- All core tests: 278 pass (205 and 73).
- All app tests: 217 pass in 30 groups. All tap tests: 28 pass, 0 fail (one run, iPhone 18 Pro simulator).
- By eye, closed Duo: Eat, Today, Plan, Shopping, Recipes, a recipe and Me, each in light and in dark, at morning,
  midday or evening (14 pictures). The stone shows on each; no words are hard to read.
- By eye, iPhone 18 Pro simulator: Food rules, Weekly recipes with the BBC Good Food switch, a past day on Today, the
  search box in Log food, "My foods" and the sort on Recipes, a recipe's ingredients before its figures.
- By eye, iPhone Duo simulator, the hinge moved while the app ran (closed, half open at 130 degrees, open, closed
  again; midday, light): the app changes size each time, with no black bars. Open: Today, Eat, Plan, Shopping, Recipes
  (4 whole cards), Me, and a recipe with its ingredients and method side by side. Xcode's "app-resizability" skill
  found nothing to change: the launch screen is set, no full-screen key, and no old screen-size code.

Left:
- The plates for Eat's card (DR-43) are not made: the card shows the emoji. The pictures for the worktop (DR-42)
  are done; `tools/worktop/README.md` has the steps and the words, and Codex's source pictures are in
  `Private/worktop/`. The first 25 pictures left the week's Codex figure at 14%; the last 22 took it to 15%.
- The contrast rule changed with the stone's photograph (DR-41): quiet words 4.5 to 1 on the stone, 3 to 1 on its
  worst specks. Before: 4.5 to 1 on the tiles' worst point.
- The new build (`34676df`) is on the owner's Duo since 14 December 2026, 17:48 (EZFeed Dev, the owner's yes): installed,
  starts and keeps running, `ai: attest ok`, no store error. The owner has not yet looked at it. Its phone checks:
  `docs/phone-checks.md`, "The review's changes".
- Nothing is on GitHub: the commits are on the branch `focused-screens` on this Mac (the owner: "save in steps, do
  not send").

## 11 December 2026: a label that can't be read says so (DR-34)

The owner: a label photo said "Reading later" for hours. The phone's AI log showed 3 reads, each with a name and no
values, so nothing was saved; after 3 tries the app stopped, but the row kept "Reading later".

Built (owner's choice A):
- No values found: "Can't read the label." at once, with "Photograph again" and "Done". The same photo is not sent
  again. A label that used its 3 tries shows the same, and its food page has "Photograph again".
- "Photograph again" replaces the label's photos; the food is saved once, not twice.
- No signal uses no try: a label waits for signal as long as it takes.
- Sharper label photos: the AI package caps a photo at about 1.15 million pixels, and the app already sent about
  1.08 million. So the phone now keeps only the part with printed words (Apple's Vision, on the phone, free) before
  it makes the photo smaller.

Checked: label tests (PacketFlowTests, LabelPhotoTests: 20 pass, one with Vision on a drawn table). Left: the owner
photographs a label on the phone.

Fixed after GitHub's tap-through tests ran out of time (since the time-of-day colours came back): the glow drifts all
the time, so on GitHub's slower machines the app never went still and a test waited 60 seconds at each tap. Under a
fixed clock (`-clock`: EZFeedDev's tests and screenshots only) the glow now stands still, as with Reduce Motion. The
real app is not changed. That was not the whole cause: GitHub's next run still waited 60 seconds at each open menu
("More", "Share"), so two long tests took 2 to 2.5 minutes, over GitHub's limit of 2 minutes a test. The limit is now
5 minutes (`.github/workflows/ci.yml`); a test that really hangs still ends there, and the log names it.

## 11 December 2026: the time-of-day colours again, real recipe photos, whole cards (DR-32, DR-33)

The owner, on the phone: a colour for every tab "went a bit overboard"; the new recipes showed made pictures, not their
own photos; Eat's card split its picture into three; and "New this week" cut off half a card.

Built:
- The five tabs stay. The colours follow the time of day again: blue mornings, then the day and evening colours, the
  same on every screen. Eat and Today keep the glow all day.
- Eat's card has one picture across its top: the recipe's own photo, else the food's picture.
- A new recipe's card loads the photo from the recipe's page. The phone keeps it in its cache folder (not iCloud).
- "New this week" shows only whole cards: one on the closed phone (the owner's pick: A, with arrows and dots), two in
  the laptop pose, four across the open phone. Open, the page is one column: the cards across the top, "My recipes"
  under them in two columns, one each side of the fold.
- No stored field changed (`Schema/` is the same).

Checked on this Mac (simulator). Full set after the colours and photos: core tests 189 + 66 pass; app tests 178 pass,
2 skipped on purpose; tap-through tests 26 pass; the real app version (EZFeed) builds. The card change came after that
run, so the full set ran again before the push (see the pull request). Looked at in the iPhone Duo simulator: morning,
midday and evening, light and dark; closed, open, book and laptop poses; the largest text. A test checks every colour
pair for 4.5 to 1. Fixed after looking: a thin strip of the next card at the page's edge, and a tap test that tapped
the arrow again while the cards still slid.

Left: the owner looks at it on the phone. The made-up ideas have drawn photos; real ideas load theirs from the web.

Fixed after GitHub's tests failed twice (its test phone is set to the USA, and it is slower):
- A tap test looked for "08:00"; a US phone writes "8:00 AM". Only the test was wrong.
- A real fault: a meal logged while the week's first plan was being made (about a second, longer on a slow phone)
  was planned too, so Plan offered "Swap lunch" for a lunch already eaten. Now that meal is left out. A new test
  (`dr24_aMealEatenWhileTheWeekIsPlannedIsNotPlanned`) failed before the fix and passes after it.

## 11 December 2026: five tabs, one job each, a colour for each (DR-31)

The owner: the screens are too busy, hard to tell apart, and not colourful enough. I drew three ways; the owner picked A
(five tabs, strong colour).

Built:
- Five tabs: Eat (blue, opens first), Today (violet), Plan (teal), Shopping (green), Recipes (pink). Me (slate) is a
  button on Today; My foods is in Me.
- Eat shows one meal. Food planned for now comes first, so the idea and the plan no longer give two answers. "Ate it"
  logs the whole meal. "Something else" has other ideas and the fridge photo. "Log food" has Type it, Scan, Same as
  yesterday and Recent.
- Today: three rings on the closed phone too, what is low, and everything eaten. Vitamins and salt are one tap away.
- Plan: seven day circles and one day's meals. New plan, the week's targets, the day's nutrients and last week are in "…".
- Shopping and Recipes each have their own tab. New recipes are big cards that scroll sideways.
- Small food pictures in place of the letters. The morning light is on Eat only.
- No feature went away. No stored field changed (`Schema/` is the same), so the owner's data is not touched.

Claude's own choices are in the plan under "The five tabs, as built". New files: `App/Design/Place.swift`,
`App/Design/FoodPicture.swift`, `App/Week/EatNow.swift`, and the screens named in `CLAUDE.md`.

Checked on this Mac (simulator), full set on the final code: core tests 189 + 66 pass; app tests 178 pass, 2 skipped
on purpose (the paid accuracy test and the real-service check); tap-through tests 26 pass. The real app version (EZFeed)
builds. Looked at in the iPhone Duo simulator, light and dark: every tab, page and sheet closed; the tabs open and in
the laptop pose; the largest text; the morning light on Eat. Fixed after looking: long shopping names at the largest
text, sideways cards that went under the side bar's buttons, a heavy shadow on the open Eat, and the meal's name when a
dish is to be cooked (a new test).

On the owner's phone since 11 December 2026, 18:54 (EZFeed Dev): no secret keys in the app, it started, the store and
Health opened, no faults in its log.

Left: the owner looks at it on the phone (closed, open, laptop pose), in daylight too. The weekly hunt's real ideas were not seen in
the new cards: only made-up ones.

## 11 December 2026: a tap while the week is being planned was lost

GitHub's app tests failed once on pull request 1: after "Cook today" no "Undo" came. The fault was in the app, also on a
phone. The app makes the week's plan at the first open after Sunday 18:00, and that takes up to 8 seconds. A dish added
or swapped in that time lost its line and Undo, and its meal could get too many foods.

Fixed: "Add to this week" and "Cook today" wait for the week's plan, then add the dish. A meal swapped meanwhile stays
as it is, with its Undo. Three new tests in `AppTests/PlanFlowTests.swift` failed before the fix and pass after it.

GitHub's time limit for the app tests is now 35 minutes, not 25: a good run takes 21.

Checked on this Mac (simulator), full set on this code: core tests 188 + 66 pass; app tests 164 pass, 2 skipped on
purpose; tap-through tests 23 pass, and the test that failed on GitHub passed 5 times in a row. The real app version
(EZFeed) builds. All 8 of GitHub's checks passed; pull request 1 was merged the same day. EZFeed Dev with the fix went
on the owner's phone at 15:13: it starts and opens its data. The fix itself was not tried on the phone.

## 11 December 2026: Design T16, the app compared with the approved pictures

The 7 pictures the owner approved on 8 December 2026 were put beside the same 7 screens of the app (iPhone Duo
simulator, made-up data): Today closed in light and dark, Today open, Food, a recipe, Week, and Today in the laptop pose.

Fixed:
- Rows showed beside and under "Type it" and "Scan". The buttons now stand on the page colour.
- The Recent chips went under the tab bar and into the fold. The row now stops at the column's edge.
- Laptop pose: the fold cut the card's second line. The top half is now shorter: one greeting line, and "Low today"
  beside the rings.
- Open and laptop: the fridge photo is a third button, "Fridge", in the card's row. With bigger text it goes under the
  other two.
- Open: "This week" is a box with 7 upright bars. A bar opens its day.
- The first ring starts at the margin; before, it stuck out by 5 pt.
- The Logged bar: smaller words, the food's short name, at most two lines, the amount always shown, and "Change amount"
  on one line. The Deleted bar uses the short name too.
- Recipe: a green tick on "Checked", and the sizes of the name and the section titles. The hunt preview has the same.
- Search hints are darker. Week names are bolder, and a line never starts with a dot. "Low today" has only its first
  words bold. The Shopping list button is as wide as its words. Groups are 12 pt apart on all four tabs.

Different from the pictures on purpose (the owner looked at the app on the phone and asked for no change):
- The big page titles and the line under them (the owner's choice, 9 December 2026). Because of them, the first plan row
  on the closed phone needs a small scroll.
- "Type it" has a keyboard picture; the approved picture and DR-6 have a microphone. A tap opens the keyboard.
- Letters in place of food pictures; tab pictures with no words on the side bar, and Back in the side column (iOS).
- The card's star is not in the button colour (DR-20: that colour means "tap here"). No "from Sunday's hunt" (DR-30).
- The oily fish line (N16), all nutrients in the recipe's table, and the lazy score "of 10".

Checked on this Mac (simulator), full set on the final code: core tests 188 + 66 pass; app tests 161 pass, 2 skipped
(the paid accuracy test and the real-service check, on purpose); tap-through tests 23 pass. The real app version
(EZFeed) builds. Looked at in the iPhone Duo simulator: all 7 screens again, the dark morning, the Logged bar in light
and dark, and Today with extra large and the largest text. Two runs of Xcode tests must not share one simulator (the
owner's other project was using "iPhone 18 Pro"), so this run had its own.

On the owner's phone since 11 December 2026, 11:53 (EZFeed Dev): no secret keys in the app, it started, the store
opened, no faults in its log. The owner looked at it there the same day: "Looks right".

Not looked at: a recipe with a photo (the sample recipe has none). Older fault, left as it is: at the largest text on
the closed phone "Type it" is taller than "Scan", because the two do not stack (DR-22).

## 10 December 2026: build step 7 (weekly recipe hunt), Claude's part built

The owner chose route C, "Anthropic's service + a password" (N13 route step 2), and said yes to two paid tests, at most
US$1.00 each.

Built (ENG-T18, Part 9):
- The hunt on Anthropic's scheduled service: every Sunday at 16:00 UK time, 11 UK recipe sites, at most US$0.50 a run.
  `tools/hunt/hunt.py` made it. It was made paused, so it cost nothing until the phone turned it on.
- "New this week" in the Food tab and on the open Today: about 5 ideas, each with a short reason and "Copy". A recipe
  already copied has "Open".
- Me > Weekly hunt: the owner pastes a key and taps "Turn on". The key stays in this phone's Keychain.
- The phone reads Sunday's ideas at the first open, hides links seen before and foods on the "never" list, and sends
  the food rules back when they change.
- New stored record `HuntRecord` (added only, E26). New parts: `App/Hunt/`, `EZFeedAI/Hunt.swift`,
  `EZFeedAI/HuntWire.swift`, `tools/hunt/`.

Choices made while building are in the plan, rule N13, "As built" (the owner can change any).

Spikes: 0a fails by Anthropic's own pages (an App Attest token can only send messages and count tokens). 0b was not
needed for this route and was not run.

Checked on this Mac (simulator), full set on the final code: core tests 177 + 63 pass; app tests 139 pass, 2 skipped
(the paid accuracy test and the real-service check, on purpose); tap-through tests 21 pass. The real app version
(EZFeed) builds. Looked at and tapped in the iPhone Duo simulator: the Food tab closed (light, and dark with the largest
text), the open Today, and Me > Weekly hunt.

Checked on the real service:
- **One real paid hunt** with made-up food rules: 10 good ideas, all on the hunt's sites, 10 searches, 18 seconds,
  US$0.16 (N11 guessed US$0.31).
- The app's own requests, in the simulator with the development key: reads that run, its cost and its ideas, and names
  a wrong key as wrong. Free.

The paid accuracy test (owner's yes, cap US$1.00): **PASS**, US$0.34, on `02b900e` plus step 7's changes
(`docs/eval.md`). It also covers step 6's changes to the AI gateway. Both paid tests together: US$0.50.

On the owner's Duo since 10 December 2026, 22:03 (EZFeed Dev, owner's yes): installed, starts and keeps running, `ai:
attest ok`, no store error.

Turned on by the owner on 11 December 2026 with a new key of its own (EZFeed workspace). `hunt.py status` then says
active, next run Sunday 13 December 2026 at 16:00.

11 December 2026, owner's choice "run it now": the phone now also reads a hunt started by hand on any day (it read only
Sunday's before). Full set again: core tests 177 + 63 pass; app tests 143 pass, 2 skipped on purpose; tap-through tests
21 pass; EZFeed builds. A second real paid hunt, with the owner's own food rules (cap US$0.50): 10 ideas, 14 seconds,
US$0.15. `hunt.py run` now waits, puts the weekly budget back, and keeps no food rules on the Mac (N10). The new
version is on the owner's Duo, and its hunt file shows that the phone read this hunt when the owner opened the app.

The owner then tapped "Copy" on a real idea on the phone (11 December 2026): copied and checked with no fault. "Figures
disagree · Salt weight?" was confusing, so a difference from the page is now in plain words (plan, N1): "More salt than
the page says", "Recipe gives no exact amount of salt" (a tap opens the line), and a mark on each row that differs. A
reason shows only when that line can explain the gap.

Also on 11 December 2026, the owner's wish: Me > "Not keen on", foods the hunt leaves out as a main ingredient (plan,
N13). New stored field `ProfileRecord.dislikedWords` (added only, E26). The hunt now also gives each idea's main
ingredients; the service has the new instructions (agent version 3). Found on the way and fixed: "tomatoes" on the
"never" list did not find "tomato" (D14).
Full set on this code: core tests 183 + 64 pass; app tests 146 pass, 2 skipped on purpose; tap-through tests 22 pass;
EZFeed builds. Looked at in the iPhone Duo simulator (closed, dark; the recipe page also with the largest text).

This version is on the owner's Duo since 11 December 2026, 04:02: starts and keeps running, `ai: attest ok`, no store
error.

A third real paid hunt, with the new instructions and the owner's own "not keen on" list (owner's yes, cap US$0.50): 10
ideas, 39 seconds, US$0.20. Checked against the 10 pages' own ingredient lists: none has a food on the list as a main
ingredient; one has 1 tsp of one, "if you have", which is allowed. The hunt's list of main ingredients is not always
complete: one chilli's left out its beans, although the page it read had them.

So (owner's question, same day) the phone now reads each new idea's page for its real ingredients (plan, N13; no AI, no
cost). Tried with the app's own code on real pages: 20 of 20 pages from the three hunts' other sites, and Waitrose,
Slimming Eats and The Batch Lady, gave their ingredients. Tesco refused the app (403 on 3 of 4 pages; later that day 8 of 8 tries worked, see below), and Nigella and
Pinch of Nom gave none (wrong for Pinch of Nom, see below), so these 3 sites left `Hunt.sites`; the service has the new list (agent version 4). Also fixed:
a page that writes its type as "recipe" in small letters was not read (also for "Copy").

Also on 11 December 2026, the owner's wish: a preview of an idea before "Copy" (plan, N13).

Full set on this code: core tests 187 + 66 pass; app tests 153 pass, 2 skipped on purpose (the check on the real service
was run on its own before the preview was added, and passes); tap-through tests 23 pass; EZFeed builds. The accuracy
test was not run again: the reader's change only adds pages it could not read before. On the owner's Duo since 11
December 2026, 06:32: starts and keeps running, `ai: attest ok`, no store error. **The preview's look was not checked on
a screen** (only its tap-through test ran), nor with a real photo.

**Sharing a Tesco page from Safari failed on the owner's Duo (11 December 2026); the cause is not proved.** The phone's
AI job log has no recipe check, so no copy was made there. The same page, shared from Safari in the iPhone Duo
simulator, arrives with the app closed and with it open behind Safari. Three real faults were found and fixed (E14):
- A page that could not be read was deleted as broken. The app can wake while the phone is locked, when the page cannot
  be read. Now it stays for the next open.
- With Safari and EZFeed side by side, EZFeed never "opens" again, so it never looked. Now it watches the folder.
- The note of a failed page was lost when the app started again. Now it stays until closed (`AI/copy-notes.json`, on the
  phone only).

The owner then pressed Copy in the app for the same Tesco page and it worked (`recipe check ok` at 06:40:03 UTC, on the
version without these fixes). **Tesco refuses the app only at times:** 403 on 3 of 4 pages early on 11 December and on
one at 06:41 UTC, then 8 of 8 tries of the same 4 pages worked with the app's own downloader on the Mac about 06:55 UTC.
So the first failed Copy was most likely such a refusal. **Sharing from Safari then worked on the phone** (a second Tesco
page; "Saved for EZFeed.", app opened 07:05:04 UTC, `recipe check ok` 07:05:13), also without these fixes. Why the first
share failed is still not known.

**The sites left out of the hunt, tried again with the app's own downloader and reader (11 December 2026, real links from
each site's list page, no AI):**
- Pinch of Nom: 5 of 5 recipes gave their ingredients. The earlier "no `Recipe` data" was wrong: it came from a page that
  only names a cookbook's pages. Back in `Hunt.sites`; the service has the new list (agent version 5).
- Sainsbury's magazine: 3 of 3 gave their ingredients.
- Love Food Hate Waste: 1 of 1 has no `Recipe` data, but the text for the check holds the recipe (check not run).
- Nigella: 0 of 3. **A fault in the app, not a block:** the whole recipe sits in `<div class="fixed-ad-container">`, and
  `PageText` dropped it as an advert (word "ad"). **Fixed:** an advert element that holds the page's `<h1>` or a marked
  ingredient is kept. Now 3 of 3 give the recipe's text. Not tried with the AI check: the page lists each ingredient
  twice (metric and cups), so a copied Nigella recipe could count some twice. It has no `Recipe` data, so it stays out
  of the hunt.
- delicious.: refuses the app. Sharing from Safari does not need the app's download; not tried.

EZFeedDev's log now has a `SHARED_...` line for each shared page (`kb=0`: Safari gave only the link). **On the owner's
Duo since 11 December 2026, 08:02 UTC, with the three sharing fixes, the Nigella fix and Pinch of Nom in the hunt:** it
starts, opens the store and keeps running; the `ai: attest ok` line was not read this time. Full set on this code: core
tests 188 + 66 pass; app tests 156 pass, 2 skipped on purpose (the check on the real service was then run on its own and
passes); tap-through tests 23 pass; EZFeed builds. The paid accuracy test was not run again: its paths changed
(`PageText.swift`), but the old and the new reader give the same text on all 14 saved pages. The owner chose to skip it
(11 December 2026). To see the shared folder on a phone, do not use `devicectl ... appGroupDataContainer`: it did not
show the app's own data file there either.

**New morning colours in dark mode (owner's wish, 11 December 2026):** the brown is gone. In the morning every screen is
blue (page, boxes, small buttons), with wide, soft yellow light from above; its middle is off the screen (`DayColours`,
`GlowBackground`, `followsTheDay` in `App/Design/Parts.swift`; DESIGN.md). The owner refused four tries: a thin sunrise at
the top edge, a round sun, a soft glow with its middle on the screen, and a narrow light from above. The fifth went on the
phone at 09:45 with only Today changed; the owner: "The home screen is the correct color, but all of the other screens
have retained the old one." Now all of them follow: tabs, the pages they open, and sheets (half-height sheets are plain
blue). It blends into the midday charcoal from 10:00 to 11:00, the yellow first. Light mode has the same light in cream.
Looked at in the simulator: the pages and sheets closed, the four tabs open, light mode, 13:00, 20:00 and the
change-over; not the Edit name sheet, the live camera, the laptop pose or the largest text. Full set on this code: core tests 188 + 66 pass; app
tests 158 pass, 2 skipped on purpose; tap-through tests 23 pass; EZFeed builds. (A first run failed 18 tap-through tests:
another project's tests used the same simulator and came to the front. They passed on a simulator of their own.) On the
phone (EZFeed Dev) since 11 December 2026, 10:27; the owner has not yet judged the other screens there.

**Not checked:** a run started by the Sunday timer; the new words on the phone.
The accuracy test's paths changed (`RecipeFigures.swift`, `RecipeActions.swift`), but only the words and the reason for
a difference, not a figure, so it was not run again (it costs money).

Left:
- After Sunday 13 December 2026, 16:10: the first hunt by the timer.

## 10 December 2026: build step 6 (typed meals and the fridge photo), Claude's part built

Built (ENG-T16 typed meals, Part 7). Checked with recorded answers only, so no AI cost:
- "Type it" has "Read this meal": the AI splits the words into foods, then picks a food for each from a short list, own
  foods first (E40). The owner checks, changes or removes each one, then "Log all", with one Undo. An item with "No
  match" holds the meal back until a food is picked (E39).
- A typed meal is saved before it is read (`MealRecord`, new, added only, E26). With no signal it waits on Today and on
  its day's list, and is read when signal returns. "Pick foods" logs it by hand.
- "Ideas from my fridge" on Today's card: one photo, the foods found, at most 3 ideas with "Ate it", and the shopping
  lines the owner already has, ticked only on a tap.
- Everyday UK words find the food table's words ("hummus", "gin", "jacket potato"), also in the owner's own search.
- New parts: `App/Meals/`, `EZFeedAI/TypedMeal.swift`, `EZFeedAI/FridgePhoto.swift`, `EZFeedRules/ShoppingMatch.swift`,
  `EZFeedRules/Log/EverydayWords.swift`.

Choices made while building are in the plan, "Typed meals and the fridge photo, as built" (the owner can change any).

Checked on this Mac (simulator), full set on the final code: core tests 177 + 51 pass; app tests 122 pass, 1 skipped
(the paid accuracy test, on purpose); tap-through tests 19 pass. The real app version (EZFeed) builds. Looked at and
tapped in the iPhone Duo simulator: closed (light, and dark with the largest text) and open; Today with a waiting meal
also in the laptop pose.

On the owner's Duo since 10 December 2026, 20:09 (EZFeed Dev, owner's yes): installed, starts and keeps running, `ai:
attest ok`, no store error.

**Not checked:** a real AI answer for a typed meal or a fridge photo; the new screens on the phone.

Left:
- On the phone: type a real meal, type one with no signal, take a real fridge photo.
- The paid accuracy test was due again (DX13): the AI gateway, the transport, the job list and `project.yml` changed.
  Done the same day with step 7: it passed.
- Seen, not fixed: in the laptop pose the fold cuts the card's second line ("232 g · 264 kcal") until the top half is
  scrolled.

## 10 December 2026: a scanned food's name can be changed

The owner asked for this: a packet's name often does not say what the food is.

Built (no AI, so no cost):
- A pencil beside the name, on the screen after a scan and on the food's page in the Food tab (`App/Screens/FoodName.swift`).
  It opens "Edit name"; "Use pack name" takes the old name back.
- New stored field `FoodRecord.ownName` (added only, E26). The pack's name stays in `name`, and the rules go on reading it.
- Only scanned and photographed packets can be renamed. Meals logged before keep their name (E2).
- The choices made are in the plan, "A scanned food's own name" (the owner can change any).
- The `day` sample has one more made-up food, a scanned packet with a poor name.

Checked on this Mac (simulator), full set on the final code: core tests 170 + 42 pass; app tests 107 pass, 1 skipped (the
paid accuracy test, on purpose); tap-through tests 15 pass. The real app version (EZFeed) builds. Looked at and tapped in
the iPhone Duo simulator: the food's page closed, open, and in dark mode with very large text; the screen after a scan,
closed, in a test build that opened on it (the simulator has no camera).

On the owner's Duo since 10 December 2026, 19:22 (EZFeed Dev, owner's yes): installed and starts, `ai: attest ok`, no
store error.

**Not checked:** a real scan, and the name edit, on the phone.

Found, older than this change, not fixed: at the largest text size, the words typed in the Food tab's search box run over
the clear button and the box edge, and "Usual amount" on a food's page breaks inside the words.

## 10 December 2026: build step 5 (week plan and shopping list), Claude's part built

The owner confirmed on 10 December 2026 that the camera is the right way up (Duo open).

Built (ENG-T7, ENG-T12, Design T8 Week tab, Design T10; no AI, so no cost):
- The Planner's rules (`EZFeedRules/Planner/`): plans each meal from the owner's own foods and recipes against the
  targets. The "never give way" rules always hold. `Leftovers.swift` keeps the safe times of cooked food (N6, E1);
  `ShoppingList.swift` makes the list by shop aisle (N14).
- The plan on the phone (`App/Week/`): made by itself on Sunday at 18:00, or at the first open after it (E59). A log
  that was not planned plans the rest of today again, with a line and Undo (DR-24). A later meal that now breaks a
  limit is swapped, with a line and Undo (E54). New stored records: `PlanRecord`, `BatchRecord` (added only, E26).
- Week tab (DR-3): "Meets 8 of 9 targets", what is low, "Shopping list (20)", Monday to Sunday with a bar and "Swap".
  Open screen: the chosen day on the right.
- Today: "Today's plan" with "Ate it", "Cooked it" and "Swap" on each row; what to freeze, move or bin.
- Shopping list: tick a line, mark a staple, Share, "Add to Reminders" (only adds, to a list named "EZFeed").
- Recipe page: "Add to this week" and "Cook today".
- `-sampleData week` now holds 15 more made-up foods, so its plan is sensible.

Choices made while building are in the plan, "Week plan, as built" (the owner can change any).

Checked on this Mac (simulator), full set on the final code: core tests 169 + 42 pass; app tests 102 pass, 1 skipped
(the paid accuracy test, on purpose); tap-through tests 13 pass. The real app version (EZFeed) builds. Looked at in
pictures: Week (also dark), Today, a day, Swap, the shopping list and the recipe page; Week and Today also at very
large text. The pictures led to three fixes: dry weights on the shopping list, no double food in Swap, whole words at very
large text.

After that full run, one look fix (owner, 10 December 2026): on a recipe line, the minus button is now the same size
as the plus (`App/Recipes/RecipeLineSheet.swift`). Checked in pictures (dark, and very large text) and with the recipe
and word tests only (25 pass), not the full set.

Then looked at and tapped in the iPhone Duo simulator (owner's request, 10 December 2026), closed, open, half open and
in the laptop pose: Week, Today and the shopping list fit in all four. Tapped: minus and plus on a recipe line (same
size, 10 g steps), a tick on the shopping list, a day on the open Week, "Ate it" on Today's plan, Swap (rice to salmon)
and its Undo. One fix: the shopping list's white boxes were wider than the buttons below them; the edges now line up
(`App/Screens/ShoppingListView.swift`).

After both look fixes the full set ran again: core tests 169 + 42 pass; app tests 102 pass, 1 skipped (the paid accuracy
test, on purpose); tap-through tests 13 pass. The real app version (EZFeed) builds.

On the owner's Duo since 10 December 2026, 16:07 (EZFeed Dev, owner's yes): installed, starts and keeps running, `ai:
attest ok`, no store error. The app made no plan by itself: the first one starts with the owner's tap on "Make this
week's plan" (or on Sunday at 18:00), from 10 foods.

**Not checked:** the new screens on the real phone.

Left:
- On the phone: the Week tab (open and closed), Swap, the shopping list in Reminders, the Sunday 18:00 plan, the "Move to
  fridge" notice, and how long a week's plan takes (ENG-T12; the app log's `WEEK_PLANNED` line has the time).
- From step 4, not reported yet: "Search UK packets", sharing a page from Safari, a real recipe copy.
- `project.yml` changed (Sunday background task, Reminders text). It is on the paid accuracy test's list, so the test
  is due again by the letter of the rule (DX13). Nothing that the test measures changed.
- E57 asked for 2 weeks of use before step 5. The owner had used the app for about a day and said to carry on.

## 9 December 2026: the owner's phone test, Thai foods, packet search

The owner's phone test (EZFeed Dev on the Duo): barcode and label photo work. Three problems:
- The camera picture was on its side with the Duo open (Apple's scanner screen does not turn on the inner screen).
  Fixed: the app's own camera screens (`App/Camera/BarcodeScanner.swift`: `BarcodeScanner`, `LabelCamera`) turn the
  picture with Apple's rotation coordinator, for the scan and the label photo. On the phone since 21:17; the owner
  has not checked it again yet.
- BBC Good Food's chilli showed "Figures disagree" (beef). Its figure fits about 12% fat mince; the app counts "lean
  mince" as 5% fat. The owner keeps 5% (he buys it), so the chilli keeps "Figures disagree".
- Thai green curry lines found no food. Owner's choice C: foods from the Australian table (FSANZ AFCD Release 3:
  green curry paste, shrimp paste, soured cream; `tools/make-afcd-foods.py`, licence terms in the file), USDA
  lemongrass and almond butter, the nearest UK food for galangal, palm sugar, baby corn, Thai aubergines and
  shallots, and "Search UK packets" on a recipe line (Open Food Facts by name; only the food's words are sent).
  The BBC Good Food Thai green chicken curry joined the test pages (14 now). Also fixed: "2 tbsp or 4 tsp sugar"
  read "or 4 tsp" as part of the food.

Sixth accuracy test (owner's yes, cap US$1.00; revision `3926994`): **FAIL**, US$0.35. The Thai curry passed with
every line matched. The AI gave "nut butter (we used almond)" no food (run 5: peanut butter), so the oats missed 3
hand-worked figures. The owner chose A: add USDA almond butter.

Seventh accuracy test (owner's yes, cap US$1.00; revision `a7036f1`): **FAIL**, US$0.36. The AI picked almond
butter but wrote its ID as "usda-168588", not "cofid:usda-168588", so the check did not know it and the oats
counted no nut butter. The AI guessed 2 sweet potatoes at 400 g (runs 2, 4, 5 and 6: 500 g), so the curried lentil
soup was 353 kcal against the page's 421 (bar: 358). The owner chose A:
- An answer naming a listed food without its kind counts when exactly one listed food ends that way
  (`[AIChoice].listed`, for recipe lines, food picks and packet matches).
- Fixed weights on the phone for a count of a common whole item (`Measures.wholeItems`, as bought, medium only):
  sweet potato 250 g (the middle of Tesco about 250 g, Waitrose 294 g and M&S 150 g), pepper 160 g (British
  Dietetic Association: half a pepper is 80 g), garlic clove 3 g (USDA and FSANZ). Onions, carrots and parsnips
  stay the AI's estimate: no UK weight found, and the AI gave the same figure in every run. FSANZ's own medium
  sizes are larger than UK shop sizes (sweet potato 420 g, red pepper 271 g), so they were not used.

Eighth accuracy test (owner's yes, cap US$1.00; revision `5f8ae55`): **PASS**, US$0.35 in 14 requests. The new
baseline in `docs/eval.md`. Hand-worked dishes 18 of 18; page calories within 15% on 8 of 8 compared; copied lines
and steps the same as run 7. The curried lentil soup passed by 0.5 kcal: the app takes peel off "2 sweet potatoes,
scrubbed", but scrubbed ones keep their skin (`TODOS.md`). Eight paid runs today: about US$2.75 in all.

Checked on this Mac (simulator), full set: core tests 132 + 42 pass; app tests 82 pass, 1 skipped (the paid
accuracy test, on purpose); tap-through tests 8 pass. Not checked yet: the camera with the Duo open and closed, and
"Search UK packets", on the phone.

## 9 December 2026: build step 4 (recipe copy), Claude's part built

Built:
- Recipe reader (ENG-T13): `EZFeedRules/RecipePage/` reads a page's recipe (JSON-LD first), its servings, times,
  photo and the page's own figures. A page with more than one recipe asks which (E15).
- Matching (ENG-T14): `EZFeedRules/Matching/` turns each line into grams of a food-table food, with yield and edible
  tables. Sonnet checks the result (`EZFeedAI/RecipeCheck.swift`); its fixes show as "Checked · n fixes" with Undo or
  Put back on each fix (Design T11, `App/Recipes/RecipeFixesView.swift`). Lines the owner set are never changed (E3).
- Copy: Food tab > Add > "Paste a link" (`App/Recipes/RecipeCopyView.swift`): 4 ticking steps; plain problems ("Site
  blocked the copy.", "No recipe on this page.", "No signal."). Safe links only: https, no local address, a page up
  to 5 MB, 5 redirects at most, each checked (E20).
- Share from Safari (ENG-T15): `ShareExtension/` saves the page to the App Group folder "Shared pages"
  (`Shared/SharedPage.swift`); the app copies it at the next open (E14). No signal: the page waits.
- Recipe page (`App/Recipes/RecipeView.swift`): photo, site link, Serves 1-12, hands-on, lazy score, freezes well,
  per-serving figures (worked out beside page says), "Figures disagree" with a cause, ingredients (tap a line to fix
  it), method, "Log it", Delete with a confirm (DX15).
- Photo size (ENG-T19, E52): the photo's long edge is cut to 1,600 px at most.
- Accuracy test (ENG-T20, DX-T7): `AppTests/RecipeEvalTests.swift`, `tools/eval/run.sh`, `docs/eval.md`. It stops
  before any request that could take spend over the owner's cap. Inputs (13 pages from 6 sites, 3 worked by hand)
  are in `Private/eval/` (not in git).
- `tools/show-screen.sh recipe` shows a made-up checked recipe; `-sampleData week` holds 3 made-up recipes.

Choices made while building (the owner can change any of them):
- "Figures disagree" names the likely cause (for example "Tomatoes weight?").
- An unknown share of up to 5% of a recipe's weight still counts as checked.
- Before a check, a serving is taken as 300 g.
- A recipe counts as oily fish when a serving holds 40 g or more of it (liver: any amount).
- The check may mark water, or herbs and spices under 5 g, as "Negligible" (never salt).
- Downloads use a Safari user agent (some sites refuse others).
- A check that fails on the text alone is tried again whole.
- A shared page that fails shows a note on the Food tab until the app closes.
- Recipes come after My foods on the Food tab. The lazy score reads "of 10".
- "Copy again" was dropped (paste the link again instead).
- Apple marks the share extension's page reader as old in iOS 27, but it is still the only documented way. One
  warning is kept, with a comment.
- The accuracy test counts 2 characters a token for its worst case (safe side).
- Waitrose and Tesco refuse downloads from this Mac, so the test pages come from BBC Good Food, BBC Food, Jamie
  Oliver, Mob, Olive and one older Waitrose copy.

Checked on this Mac (simulator):
- Full set: core tests 115 + 34 pass; app tests 80 pass, 1 skipped (the paid accuracy test, on purpose); tap-through
  tests 8 pass.
- Screens: the Food tab with recipes, and a checked recipe page (`tools/show-screen.sh recipe`).
- Second timing (DX-T8), from a fresh copy with no `Config/Local.xcconfig`: doctor 0 s, core tests 8 s, today screen
  32 s; 40 s in all (aim: under 5 minutes).

First accuracy test (owner's yes, cap US$1.00; revision `695107e`): **FAIL**, US$0.33 in 13 requests. Causes:
- The short list missed the main foods: the food table search needs every word ("lean minced beef" never found
  "Beef, mince, raw"; "sweet potatoes" filled with plain potatoes). The AI rightly said "none", so most recipes
  counted only their vegetables (chilli: 82 kcal against the page's 380).
- "400g tin chickpeas": the line reader took "tin" as a second measure and lost the tin's state.
- Two BBC Food pages: the answer checks refused the answer (`AI_CHECK_FAILED`); the log did not say why.
- One Mob page: the AI named foods not on 9 lines' lists; its answer was not kept, so the cause is unknown.
- "A pinch of salt" (0.5 g) was under the 1 g minimum, so it waited for the owner.

Fixed in `9977ea8` (core tests 117 + 38 and the app's recipe, eval and gateway tests passed):
- A recipe line's short list ranks food names by how many of the line's words they hold
  (`EZFeedRules/Matching/FoodQuery.swift`): plurals and "-ed" fit; describing words ("lean", "skinless", "5% fat")
  never name the food; after "in" or "with" a word counts less ("tuna in olive oil"); a name whose first part is
  the food comes first; plain foods before dishes ("homemade", "takeaway"); then the line's state. Word swaps for
  the food table's own words: chickpeas (chick peas), breast (light meat), thigh (dark meat), yoghurt (yogurt),
  pasta shapes (pasta), passata (canned tomatoes), berries (the berry foods). Breast milk is never listed. The
  owner's own search is unchanged. Test: `n2_theMainFoodLeadsTheShortList` (14 lines from the run).
- A tin after a weight is the container. Pasta shapes join the yield table (2.4 times when cooked).
- Recipe lines may hold 0.1 g to 3 kg (typed meals keep 1 g to 3 kg).
- A refused answer's `ai:` line says why, for example "2 of 19 lines not answered (17, 18)" (line numbers only).
- The accuracy test keeps each request's lines, short lists and raw answer in its private result file, and its
  summary no longer stops on a missing value.
- Owner's choice (9 Dec 2026, option A): a line only for serving ("rice, to serve") is left out of the recipe's
  figures and shows "To serve"; "plus extra to serve" still counts (N2).

Second accuracy test (owner's yes, cap US$1.00; revision `9977ea8`): **FAIL**, US$0.34 in 13 requests. All 13
recipes copied and checked; no refused answers; no unclear lines. Calories within 15% of the page: 8 of 11 (the 2
Mob pages print none). Protein: 6 of 11. Hand-worked dishes: 9 of 18 figures off. Causes:
- Tins: "330g can sweetcorn drained" found no canned sweetcorn, so it counted nothing; tuna and sweetcorn drain to
  more than 60% of the tin.
- Made-up stock ("1l hot vegetable stock") had no food, so the soup's salt was missing.
- "Lean" only broke ties, so "1kg/2lb 4oz lean beef mince" counted as plain mince: that chilli was 38% over the
  page. The line reader also kept "oz" as a food word.
- "Nut butter" found no food (CoFID has peanut butter and almonds only).
- The phone's grams took the AI's state, not the line's ("400g tin": the tin as bought).
- "600g carrots (no need to peel)" counted as 540 g; plain "milk" was whole UHT milk; "600ml/1 pint milk" read
  "pint" as part of the food.

Fixed after `9977ea8` (core tests 122 + 38 and the app's recipe, eval and gateway tests pass):
- A weight then a tin is the tin as bought, and fits a "canned, drained" food first. Tuna drains to 70%, sweetcorn
  to 80%, other tins 60% (`Yields.drainedShares`).
- Made-up stock counts as its cube, 10 g a litre (`Yields.stockCubeGrams`); the AI is told to pick the cube when
  no made-up stock is listed (one sentence in both recipe prompts).
- Describing words ("lean", "skinless") count 1 point, so "lean" puts "extra lean" first; plain foods come before
  dishes; "nut" also finds peanut butter and almonds.
- The phone's grams keep the line's own state; "no need to peel", "unpeeled" and "skin on" count all of the weight.
- Plain "milk" lists semi-skimmed first (the UK default). A pint or "fl oz" after "/", and "2lb 4oz", repeat the
  first measure.

Misses that looked like the page's or the test's, not the app's. The owner chose C (9 Dec 2026): teach the app
first.
- Overnight oats, hand-worked: the salt is a pinch named only in the method; the app read the ingredient list only.
  Now a pinch of salt only the method names gets its own line, "Pinch of salt (in the method)"
  (`EZFeedRules/Matching/MethodSalt.swift`). A pinch of salt is a fixed 0.375 g on the phone (a sixteenth of a 6 g
  teaspoon, NHS), and a teaspoon of salt 6 g. The hand-worked pinch moved from 0.3 g to the same 0.375 g.
- Vitamin C: the hand-worked dish counts "mixed berries" as half raspberries; the app picked one berry. Now "Berries,
  mixed, raspberries and blueberries, raw" is a food of its own, made from CoFID's two foods when the table loads
  (`CoFIDTable.mixes`, ID `mix-berries`).
- Jamie Oliver's chickpea curry: every line matches the page, and the lines add up to about 90 kcal a serving (8
  servings). The page prints 149 kcal. Its own ingredient list cannot give that figure. Not changed: still a fail
  against the page.

Third accuracy test (owner's yes, cap US$1.00; revision `7d4ee43`, new inputs `a1f063b37e08e1ac` after the pinch
change): **FAIL**, US$0.34 in 13 requests. All 13 copied and checked. Hand-worked dishes: 17 of 18 figures within
the bar (was 9 of 18). Calories within 15% of the page: 8 of 11; protein 9 of 11. The misses:
- Overnight oats, fibre unknown: the AI picked low-fat yogurt, whose fibre CoFID never measured; one such line over
  5% of the weight makes the dish's fibre unknown (never a low guess). Fixed: plain or natural yogurt lists whole
  milk yogurt first (the UK default; "low fat" still finds low fat), and "natural" finds CoFID's "plain".
- "Large handful chopped parsley" (15 g): the AI called it negligible; the answer check made the line wait for the
  owner, as it should. Both recipe prompts now say a handful or bunch of fresh herbs is more than 5 g.
- Brandy, oyster sauce and fish sauce: CoFID has none, so the lines show as missing (correct).
- Three page figures that look like the page's own choice, not the app's:
  - Jamie Oliver's chickpea curry: page 149 kcal, its own list about 90 (app 91).
  - BBC Good Food overnight oats: page 348 kcal and 13 g protein; app 291 and 8.8; hand-worked 295 and 9.3. The
    page's figure fits milk in place of "100ml water (or milk)" (about 337 and 12.3).
  - BBC Good Food chilli: page 380 kcal, app 308. The app reads "lean minced beef" as CoFID's extra lean (4% fat);
    BBC Food's chilli, also "lean beef mince", matches extra lean exactly (420 against 420). CoFID has only plain
    (16% fat) and extra lean mince, so one of the two pages misses with either.

After run 3, the owner chose (9 Dec 2026):
- A: add the foods CoFID lacks. Fish sauce and oyster sauce now come from USDA FoodData Central (public domain;
  `EZFeedRules/CoFID/extra-foods.json`, made by `tools/make-extra-foods.py`; names end "(USDA)"). Brandy, whisky,
  rum, gin and vodka find CoFID's own "Spirits, 40% volume".
- B: the three page figures above are marked `pageDiffers` in `Private/eval/list.json`: each run still shows them,
  with the reason, but they do not fail the run (`docs/eval.md`, Pass bar).

Fourth accuracy test (owner's yes, cap US$1.00; revision `bfc5ed1`): **FAIL**, US$0.32 in 13 requests. Hand-worked
dishes: 15 of 18 figures within the bar. Two faults were mine, from run 3's changes; the rest is the AI choosing
differently from run 3 on vague lines:
- Fault: the phone sent its 0.375 g pinch of salt as "phone grams: 0" (whole grams only); the AI gave 0 and the line
  waited. Fixed: phone grams under 10 g go with one decimal, and when the phone gave a line's grams, an AI amount
  out of range no longer makes the line wait.
- Fault: the AI split "plain yogurt and naan bread, to serve" into "plain yogurt" (now counted: low-fat yogurt,
  fibre unknown) and an added naan line. Fixed: the answer check never changes the words of a line only for
  serving.
- BBC Good Food chilli: the answer skipped all 16 lines; the check refused it, and the recipe stayed "not checked".
  The app itself tries again later (N12, up to 3 tries in 24 hours); the test now does the same and says how many
  tries it took.
- AI choices that changed since run 3: "1kg lean beef mince" became plain mince (579 kcal against the page's 420;
  run 3: extra lean, 420); "large handful chopped parsley" became 30 g (vitamin C 22 mg against the hand-worked
  15.6 mg, which counts 10 g); "50ml brandy" now counts as spirits (698 kcal against the page's 572; without it,
  642; the method flames it "if you like").

After run 4, the owner chose (9 Dec 2026, all option A):
- "Lean" means a lean food: when lean foods fit a line that says "lean", only they are listed (`FoodQuery`).
- Vague amounts of fresh herbs have fixed weights (`Measures.herbAmounts`: handful 10 g, large handful 20 g, small
  bunch 15 g, bunch 30 g, large bunch 45 g). The hand-worked parsley moved from 10 g to the same 20 g.
- Optional lines count. Jamie Oliver's orange chicken energy is marked `pageDiffers` (the page leaves out the
  brandy).

Fifth accuracy test (owner's yes, cap US$1.00; revision `3e3b30d`): **PASS**, US$0.36 in 15 requests. The first
baseline in `docs/eval.md`. Hand-worked dishes 18 of 18; every page line and step copied; 2 checks needed a second
try. Five paid runs today: about US$1.69 in all.

Left for later (`TODOS.md`): figure "fixes" that change nothing; an added line that repeats a serving line; answers
that skip every line (3 of 26 checks in runs 4 and 5; the retry covers them).

Not checked yet:
- Share from Safari on the Duo: EZFeed Dev with the share extension is on the owner's phone (9 Dec 2026), after the
  owner made the App ID `com.tracker.ezfeed.dev.share` (App Groups: `group.com.tracker.ezfeed.dev`) by hand.
- A real copy on the phone (needs signal and a real site).

Left:
- The label photo omega-3 prompt (waits for the accuracy test: DX13).

## 9 December 2026: details asked again after every fresh start (fixed)

The owner: after each reinstall the app asked for his details again. Cause: his height and weight come from Apple
Health, which the app holds in memory only (N10). At a fresh start the app checked "profile complete?" before reading
Health, found no height or weight, so it skipped Health and showed the first-run screen. Any fresh start did this,
not only a reinstall.

Fixed: Health is read at every open once birth date and sex are saved (`AppModel.readsHealthAtOpen`); the first-run
screen waits for that read (at most 3 s, then the app goes on without Health). Tests: `AppTests/ProfileOpenTests`.

## 9 December 2026: a scan saves, never logs

The owner scanned kitchen foods and found every one logged as eaten today: after a scan the app went straight to
Check and log, and its big "Log it" read as "save". Owner: "make it clearer".

Built: a scan (or a read label photo) now stops at "Saved to My foods." / "Already in My foods." with the food's
name and source, "Unclear: ..." if any, then "Done" (filled) and "Scan another" / "Log it" (outlined). "Log it"
opens Check and log as before. `ScanView.step(after:)` maps a lookup to the next step.

Checks: app test `part5_aScanSavesTheFoodButNeverLogsIt` (nothing in the log after a found or known scan). The
camera cannot run in the simulator, so the screen itself is checked on the phone.

Left: the owner deletes the foods logged by mistake (tap each on Today's list, then Delete); the app never deletes
log entries by itself (DX15).

## 9 December 2026: page titles and top space

The owner, trying the app on the Duo: the headings at the top of each page were not clear enough, and everything was
cramped towards the top. Cause: a small upper-case line as the page heading (smaller than the section titles), none on
Me, and 8 pt of top space where the closed Duo gives no top safe area. Owner chose option A.

Built: `PageTitle` (`App/Design/Parts.swift`): a 32 pt bold title (Today, Week, Food, Me) with plain lines under it,
and 32 pt of top space on every tab. Today's lines: greeting and date, then the eating times. Week: "No plan yet.".
Food: "11 foods" (the count beside "My foods" is gone: DR-30, never twice). Me: "Logged days: 6 of 10". The text
style `.greeting` became `.pageTitle`. DESIGN.md and the plan (DR-1) updated.

Checks: screenshots of the 4 tabs closed, morning and midday. Left: the open and laptop poses on the phone (the
simulator cannot unfold); the secondary-colour lines on the morning glow (DR-19, judged on the phone).

## 9 December 2026: omega-3 and the oily fish aim (N16)

The owner scanned kitchen foods on the Duo: scans worked. A tin of mackerel showed no omega-3, because the plan never
counted it. Owner chose option A: show omega-3 on each food and add an oily fish aim.

Built:
- `Nutrient.omega3G` (stored name "omega3G"; older builds skip it, DX-T10). Food table rebuilt with
  `tools/make-cofid.swift` from the same CoFID file (SHA-256 unchanged): CoFID's total n-3 fat, 635 of 2,887 foods.
- Open Food Facts `omega-3-fat_100g` is read; the pack's figure wins over the link's.
- Packets saved before this build gain omega-3 from their link at app open (`refreshPacketFigures`).
- Food page: "Omega-3" after the 8 label values. Week: "Oily fish: 0 · aim 1–4" (warning when over the limit).
  Me: the heading is now "Your daily targets" (owner, option A: most targets are daily; the weekly rows say
  "a week"), and its oily fish row reads "1 to 4 a week".

Checks: full set passes: core 87 + 23 (3 new N16 tests), app 53 (new: `n16_anOlderPacketGainsOmega3FromItsLink`),
tap-through 8. Week and Me screenshots checked.

Left: a label photo read does not ask for omega-3 (that is a prompt change: DX13, accuracy test first).

## 9 December 2026: build step 3 (barcode and label photo), Claude's part built

Built:
- AI gateway (ENG-T10): `App/AI/AIGateway.swift` is the only caller of Anthropic's package. Busy waits 30 s, 2 min,
  10 min (E12). Fixed codes and one `ai:` line per try (DX11, DX-T4; table in `CLAUDE.md`). Job log file
  `Application Support/AI/ai-job-log.jsonl`, 400 days. Simulator: the dev key; phone: App Attest.
- Answer checks (CEO T4, CEO-8): `EZFeedAI/AnswerChecks.swift`. Requests hold one item only (N10).
- Barcode (Part 5): VisionKit scanner (EAN-13, EAN-8, UPC-E). Open Food Facts v2, cached in My foods. Missing label
  values come from the linked CoFID food, marked "estimated"; Haiku picks the link from 5 CoFID foods; the owner can
  change it on the Check and log sheet ("Vitamins from: ...", N9, E3).
- Label photo (E32; ENG-T16's label part): nutrition table photo, then an optional ingredients photo; Sonnet reads
  them. No signal: "Reading later", tried again when signal returns (N12).
- Pack size asked once, from common sizes (N8).
- First-day kitchen list (Design T7, DR-11): type, "14 foods found", Add, the scan loop, "Open Today". Skip at
  every step.
- AI use page (Design T15, DR-28, DR-29): the month's cost by type; the paused line at the top only.
- Camera (ENG-T22): asked at the first Scan; "Camera off." [Open Settings]. Camera text in `project.yml`. The privacy
  manifest lists photos and typed words sent to the AI.
- Today and the Food tab's Add both offer Scan. New stored fields are add-only (E26; `Schema/ezfeed-schema.json`).

Choices made while building (the owner can change any of them):
- Sensible ranges: per 100 g, 0-100 g of a nutrient and 0-900 kcal; a portion 1-3,000 g; a pack 1-10,000 g. Outside
  a range the value is "unclear" and not counted.
- API errors outside the 8 codes: 500 waits like busy; 401 and 403 are `AI_ATTEST`; 400, 404 and 413 are
  `AI_BAD_ANSWER`; no status is `AI_NO_SIGNAL`. A budget error is found by its words; AI pauses until the date the
  API gives, else the 1st of next month.
- The kitchen list waits on screen only: Skip drops the typed words.
- A scanned packet is saved in My foods at once, so a second scan works with no signal.
- Label photos are deleted after a good read. Automatic label retries stop after 3 tries; the photo stays.
- Pack sizes offered: 25, 30, 40, 50, 100, 150, 200, 250, 330, 400, 500 and 1,000 g.
- Sample mode never calls Open Food Facts or the AI.
- EZFeedDev flags: `-sampleData kitchen`, `-aiRecorded` (recorded answers, no cost), `-openScreen aiUse`.
- iOS 27 replaced an Apple error type (`GenerationError` by `GeneratedContent.ParsingError`); the gateway uses the
  new one.

Checked on this Mac (simulator):
- Full set: core tests 84 + 23 pass; app tests 52 pass; tap-through tests 8 pass (kitchen list, Skip, camera off,
  logging).
- Screens: the kitchen list; AI use with a pause (`tools/show-screen.sh aiUse`).
- Secret scan: only the ignored `Private/` pages are flagged.

Not checked yet (needs the phone):
- A real barcode scan and Open Food Facts lookup.
- A real label photo read (a few cents a photo).
- The Check and log sheet for a packet on screen (pack size, "Vitamins from").

Left:
- E4 "two paused reads give one entry": typed meals, step 6.
- The made-up sample library asks the food table for "hummus"; the table spells it "houmous", so that food is
  missing from the samples.

## 9 December 2026: the owner's Apple and Anthropic set-up, first phone install

- Apple: App IDs `com.tracker.ezfeed` and `com.tracker.ezfeed.dev` (App Attest, App Groups, HealthKit, iCloud,
  Push Notifications), their iCloud containers and App Groups.
- Anthropic: the "EZFeed" workspace with a US$10 monthly spend limit; an app integration for both bundle IDs; a
  simulator key. The App integrations page is `platform.claude.com/keys/app-integrations`, not under Settings.
- `Config/Local.xcconfig` filled in, with the App Store Connect key lines copied from Little Log. `tools/doctor.sh`:
  "doctor: ready for the simulator and the phone".
- Signing: Xcode on this Mac has no signed-in account ("No Accounts"), so the phone build signs with the App Store
  Connect key (the owner's choice; the command is in `CLAUDE.md`).

Checked on the owner's Duo (EZFeed Dev, Debug build):
- Built, installed and opened. App Attest passed 2.3 s after launch (`ai: attest ok`) with the development App
  Attest setting, so Anthropic accepts development attestations. iCloud sync started.
- The phone app's `ClaudeDevAPIKey` is empty, its `ClaudeClientID` is set, and it carries the five capabilities.
- Spike 0c (OQ2), the gate for step 3: PASS. `-aiSpike photo` (`App/Dev/PhotoSpike.swift`, EZFeedDev only) draws a
  made-up packet label with a per 100 g and a per-bar column and sends it as one photo through App Attest to
  `AIModels.careful`, asking for a typed answer. "spike-0c: PASS in 2.7 s: name and 8 of 8 numbers right". So photos
  and typed answers both work through the package with App Attest. Fridge photos use the same path; not run.

Not checked yet (now possible on the phone): Health, reminders, the open screen and poses (Design T4), the glow
(Design T14), Design T16, the CoFID load time.

## 8 December 2026: build step 2 (core with no AI), Claude's part built

- The owner dropped the food diary (D94). The library fills through the first run and daily use.
- Order: food rules and the food table first (core package), then the store and the log, then the screens.

Done so far (core tests on this Mac only; Linux not run here, Docker is off):
- ENG-T4 food table: `tools/make-cofid.swift` makes `EZFeedRules/CoFID/cofid-2021.json` (2,887 foods, 29
  nutrients, 451 KB) from the gov.uk spreadsheet (SHA-256 in the file). Trace = 0; "N" and blank = unknown. Fibre is
  AOAC, else NSP. CoFID repeats code 13-669, so the second food is `13-669#2`. CoFID has no sumac: the "few letters"
  test uses "cour" (courgette). Loads in about 45 ms on the Mac; the phone time is still to measure.
- CEO T1, CEO T2 and the targets: UK reference values from PHE's "Government Dietary Recommendations" (2016);
  energy from SACN 2011 (Henry equations with weight and height; activity 1.49, 1.63, 1.78); E56 full Health days.
  Checked against the sources: iodine 940 µg (SACN Iodine and Health 2014, para 65); NHS vitamin A 1.5 mg, liver
  once a week, oily fish 4 or 2; NHS weight-loss floors 1,900 and 1,400 kcal and the 600 kcal cut.
- Choices made while building: protein for "eat better" is 0.75 g per kg of current weight (DH 1991); every female
  profile gets the 2-portion oily fish limit (the app cannot know plans for a baby).
- Core rules (61 core tests): food day 04:00 (DR-14, Design T6); log entries keep their own figures and one log
  writer (E2, ENG-T6); `DayTotals` with cover and stand-ins (E48, E8, N9); `LimitCheck` with the 7-day window
  (E49, E38, E9, E36, R3-14); "never" list (ENG-T17); Recent, "Same as yesterday", logged days (CEO T5, T6 core
  parts); the "What do I eat now?" card (ENG-T11, N7, E30, E33, E34).
- More choices: an eating time is items within 30 minutes of each other (CEO-11 gives no definition); the lazy
  score is a first version (10, minus hands-on minutes / 3, minus washing-up items; Open Question 8); "never" list
  words match any part of a word ("nut" also blocks nutmeg), to block too much rather than too little.

The app (build step 2):
- Store (ENG-T9): SwiftData records for the profile, My foods and the log, every field with a default, nutrients as
  JSON that skips unknown names (E26). `Schema/ezfeed-schema.json` lists every field; a test fails on a rename, a
  removal or an unlisted new field. "Can't open your data. Nothing deleted." with Try again (DX-T5, DX15).
- Apple Health, read only (CEO T3, ENG-T8): weight, height, resting and active energy, and worn hours (heart-rate
  hours). Read at each open, held in memory, never stored (N10). The Health text: "Weight, height and energy set your
  targets." (ENG-T22). Privacy manifest added; it must list the AI request from step 3.
- Screens: first run "About you" (birth month and year, sex, height, weight, activity, goal, Apple Health); Today
  closed (Design T3: greeting with eating times, numbers line, Low today, warning lines, the card, Recent with Same as
  yesterday, the eaten line, Type it); Today open flat or book (Design T4: rings, card, Recent, Nutrients today on the
  left; Logged today and the last 7 days on the right, with `ArrangementView`) and laptop (read above the fold, tap
  below it); Check and log (DR-7, DR-13) with Save and Delete; Logged today with swipe delete and Undo; Type it (a
  search on the phone, own foods first, E40); Food (My foods, search, food page with usual amount, liked and never);
  Me (logged days, median log time, aim and range, need, your targets with their source behind a tap, you, eating
  times, meal reminders, never list); Week ("No plan yet." and the last 7 days).
- Meal reminders (Design T9): "No lunch logged." at each meal's end when nothing is logged, with "Same as yesterday's
  lunch" (logs with the app closed) and "Open". Planned again after every change; off with the Me switch.
- Expiry line (ENG-T19): the build date goes into the app; from day 80 Me and Today show "Expires 8 March: update in
  TestFlight." Use check (ENG-T21): Me shows "Logged days" and "Median log: 7 s".
- Movement (Design T12): numbers count, rings fill, the answer slides in, the Logged bar slides up with a light tap,
  the glow drifts; all become short fades with Reduce Motion. Large text (Design T13): rows stack, Recent becomes a
  list, nothing is cut off.
- Screen words (Design T17): a test reads every screen string in `App/` and every line in `Words.swift` and fails on
  one over 8 words. Build choice: it reads the Swift files, because command-line builds do not fill the string
  catalogue.

More build choices (step 2):
- A food logged for the first time joins My foods, with that amount as its usual portion (D94: the library fills
  through daily use). "Add" on the Food tab adds a food without logging it.
- "Low today" names at most 2 nutrients that are 20% or more of their daily target behind where the day should be by
  now (never energy).
- A limit already passed blocks only foods that add to it: with oily fish over for the week an apple is still
  suggested; with salt over, only salt-free foods are. The red line stays on Today. E34's "Salt limit reached." shows
  when the limit blocks every food.
- Tuna is not oily fish (NHS, read 8 December 2026: "Fresh and canned tuna do not count as oily fish."). CoFID puts
  it in the fatty fish group, so the rule takes it out.
- A log is timed from opening Type it to "Log it"; a one-tap log from the moment the app came to the front, if under
  10 minutes. Other logs are not timed.
- The empty card has no second "Type it" button (DR-30: never the same thing twice; the bottom one is there).
  "UK advice" is not repeated on every target row; each row's source shows behind a tap.
- The dev log's number names are a fixed list (`ms`, `foods`, `days`), so no food name can reach the file.
- No food photos yet: a letter tile stands in until packets and recipes bring photos (steps 3 and 4).

Found while testing:
- Rollback (DX-T10): an older build opens a newer build's store and keeps the fields it knows, but values in a field
  the newer build added are lost. The rollback steps in `CLAUDE.md` say so. iCloud's copy was not tested.
- Today said "4 of 3 eating times" after a fourth snack. It now stops at "3 of 3" (test
  `dr12_eatingTimesStopAtThreeOfThree`).
- The simulator cannot write the app's output into Claude's scratch folder (`/private/tmp/claude-501/...`), so
  `tools/show-screen.sh` run from a copy there waits 60 s and fails with `SHOW_SCREEN_NOT_READY`. Run it from a folder
  under your home folder.

Checked on this Mac (first commit `add2e90`, pushed to https://github.com/markddyer/EZFeed on 8 Dec 2026):
- Core tests, full set: 75 of 75 pass (macOS only; Linux not run here).
- App tests, full set (iPhone 18 Pro simulator): 38 of 38 app tests and 5 of 5 tap-through tests pass. The "Store
  failed to load" line in the output is the junk-store test working as planned.
- Both versions build for the simulator with no errors and no warnings in `App/`.
- Today closed, Food, Me and Week screenshots with made-up data, light and dark, default and largest text.
- New-session start (DX-T8): a fresh copy of the files, no build folder, every simulator shut down: doctor 0 s, core
  tests 7 s, `tools/show-screen.sh today` 22 s; 29 s in all (aim: under 5 minutes). This Mac already held the
  package download cache, so a new Mac adds that download once.

Checked on GitHub (CI):
- Run 1 (`add2e90`): commit guard, core tests on Linux and macOS, and both builds pass. The app tests hung until the
  job's 45-minute limit, and GitHub kept no log. The same tests pass on this Mac, also on a brand-new simulator
  (43 tests in 85 s). Cause not found.
- Run 2 (`4f6baf5`, each test limited to 2 minutes and the step to 25): all four jobs pass. App tests 38 of 38 and
  tap-through tests 5 of 5; the step takes about 9 minutes (6 of them building). If the hang comes back, the log now
  names the test.

Not checked:
- The open screen and its poses on a Duo (Design T4): the simulator opens only from Device Hub's "Open" button, so
  `EZFEED_DISPLAY=inner` gives a black picture. The layout choice has tests (closed, side by side, open, book,
  laptop). Check on the phone.
- The glow on the phone at morning, midday and evening (Design T14, the owner).
- Reminders and Health on a phone (need signing). A phone's CoFID load time.

Left from step 2:
- Design T16 (compare with the approved mockups on the phone).

## 8 December 2026: build step 1 (set-up), Claude's part

Built:
- `EZFeedCore` package with `EZFeedRules` and `EZFeedAI` (ENG-T3). No rules yet: those start in step 2.
- `project.yml` with EZFeed and EZFeedDev, App Group, iCloud container and App Attest per environment (ENG-T1);
  App Attest started in the background at launch on phones (E53).
- The four tabs, each with its empty line, on the edge-to-edge background.
- Colour sets and text styles from the design rules, with the bundled Bricolage Grotesque font (Design T2);
  `DESIGN.md` (Design T1); EZFeedDev's styles page.
- EZFeedDev launch flags and `tools/show-screen.sh` (DX-T3, step 1 part); `tools/doctor.sh` and the commit guard
  (DX-T2, ENG-T2); CI for GitHub's own machines (CEO T7); `CLAUDE.md` and this file (DX-T1).

Checked on this Mac (no commit yet; CI has not run because nothing is on GitHub):
- Core tests: `swift test --package-path EZFeedCore` passes (0 tests: none yet). A file in `EZFeedRules` that
  imports `EZFeedAI` fails the build (E51).
- Both versions build for the simulator with no errors or warnings.
- App tests: 6 of 6 pass (`SampleLaunchTests`, the full app set today).
- `tools/show-screen.sh today` saves the Duo's outer screen in about 24 seconds; a bad flag prints
  `SAMPLE_FLAG_BAD` and exits 1.
- The styles page in light, dark and the largest text size: weights, colours and wrapping are right.
- `tools/doctor.sh`: "ready for the simulator" with no key file; `DOCTOR_HOOKS_OFF` and exit 1 with the guard off;
  a fake key in `Config/Local.xcconfig` is never printed.
- Commit guard: refuses `Config/Local.xcconfig` (`COMMIT_PRIVATE_FILE`) and a fake key (`COMMIT_SECRET`), and
  never prints the key. gitleaks finds nothing in the files to be committed.
- EZFeed (the real app) launched with `-sampleData day -openScreen styles` opens on Today and prints no sample line.
- Not yet checked: signing, a phone install, App Attest on a phone, and CI on GitHub.

Left for the owner (step 1):
- Apple Developer: App IDs `com.tracker.ezfeed` and `com.tracker.ezfeed.dev` with iCloud
  (`iCloud.com.tracker.ezfeed`, `iCloud.com.tracker.ezfeed.dev`), App Groups (`group.com.tracker.ezfeed`,
  `group.com.tracker.ezfeed.dev`), App Attest, and HealthKit (added in step 2).
- Anthropic Console: an "EZFeed" workspace with a US$10 monthly cap; App Attest integrations for both bundle IDs;
  a development key for the simulator.
- `Config/Local.xcconfig` from the example, with the team ID and keys.
- Done 8 Dec 2026: the GitHub repository (public, CEO-9) and the first commit.
- Done 9 Dec 2026: the Apple and Anthropic set-up and `Config/Local.xcconfig` (see the 9 December entry).

Notes:
- Spike 0d, first look from the Mac: 5 of 5 UK recipe pages give `Recipe` data (BBC Good Food, BBC Food, Jamie
  Oliver, Waitrose, Mob). Jamie Oliver and Waitrose put salt under the sodium name, so rule N1 now checks the page's
  own text before x 2.5. Details: the plan's "Facts established". The run from the phone is still to do.
- No app icon yet: needed before the first TestFlight upload.
- The Duo simulator opens closed. Inner-screen screenshots need it unfolded with Device Hub's "Open" button.
- Spike 0e (20 real packets) needs the owner's packets.
