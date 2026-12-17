# EZFeed review, 14 December 2026

Nothing in the app was changed. This is a list of changes to choose from. Each change has a number (R1, R2 ...), so
you can say "do R4 and R10".

How I looked: every main screen in the iPhone Duo simulator with made-up data, closed and open, light and dark, at
four times of day. The code for each area. The saved results of the paid accuracy tests and the three paid hunts
(`Private/`, on this Mac only). Two live BBC Good Food recipes and four of its list pages, read with the app's own
reader.

## 1. The short version

| You asked | What I found |
|---|---|
| BBC Good Food | Not a coincidence. The weekly hunt cannot use that site. The app itself reads it without a problem. |
| Amounts differ from the page | Three causes. Most "different" amounts are right, but the screen does not say why. Some amounts change from one try to the next. A soup's serving weight is too low. |
| Lazy score | Broken. 12 of 14 test recipes score 0 of 10. There is also no way to sort recipes. |
| Screens and flow | The five tabs are clear. Six things are in the wrong place or too deep. |
| Backgrounds | Yes, it helps. Four screens are one flat colour most of the day. A rough picture is in this folder. |
| Technical | The online tests run twice and one test fails now and then. Four small faults. |

## 2. BBC Good Food

**Found**

- The weekly hunt runs on Anthropic's service. That service refuses BBC Good Food. I tried it again today. The
  answer was: "unable to fetch from www.bbcgoodfood.com".
- So the hunt's list of sites leaves it out on purpose (`EZFeedCore/Sources/EZFeedAI/Hunt.swift`).
- The app's own reader has no problem. Today it read two live pages: chilli con carne (16 ingredients, 16 steps,
  photo) and Thai green chicken curry (12 ingredients, 9 steps, photo). So "Paste a link" and Share from Safari work
  for BBC Good Food. I tested this on the Mac with the app's reader, not on the phone.
- The hunt's ideas come mostly from one site. Easy Peasy Foodie gave 6 of 10 ideas in one paid hunt and 5 of 10 in
  another.
- A BBC Good Food list page ("Easy recipes") says it is a recipe, with one "ingredient" and no steps. The app would
  copy it and pay for an AI check.

**Changes**

- **R1. The phone finds BBC Good Food ideas itself.** Each week the phone reads three BBC Good Food list pages
  ("Quick and easy", "One-pot", "Quick and healthy"; each has 20 to 24 recipes, tested today). It reads each
  recipe's page, as it does now for each hunt idea. It drops your "Never" and "Not keen on" foods. It keeps the
  easiest ones and shows them in "New this week". No AI. No cost. Nothing about you is sent. The site's rules for
  robots allow these pages. I have not read its terms for personal use: do that before the build.
- **R2. At most 3 ideas from one site.** One new line in the hunt's instructions. Free to set.
- **R3. A list page is not a recipe.** No steps and fewer than 2 ingredients gives "No recipe on this page", with
  no AI call.

## 3. Amounts that differ from the page

**Found** (from the last paid accuracy test, 14 recipes, and the three tests before it)

1. **Right, but it looks wrong.** The app counts food as you eat it. A 410 g can of beans counts as 246 g (drained).
   1 kg of carrots counts as 900 g (peeled). 1.7 litres of stock counts as 17 g (the cube). The row shows only
   "Stock cubes · 17 g". It does not say why.
2. **Some amounts change from one try to the next.** 27 of 168 lines (16%) changed by more than 15% between the
   last four tests of the same recipes. A few of these changed because the code was fixed between tests (garlic,
   sweet potato). The rest is the AI giving a different answer.
   - No amount on the page. "Olive oil" was 15 g in one try and 30 g in the next. "Salt" was 3 g or 4 g.
   - A count with no weight. One onion was 150 g or 180 g. One shallot was 40 g to 60 g. One stock cube was 6 g or
     10 g.
   - The AI names the "state" of the weight, and the phone trusts it. "100g Kalamata olives" became 60 g in one
     try, because the AI said "as bought" and the phone drained it.
3. **A soup's serving weight is too low.** The app adds up the counted ingredients. Water counts as nothing. So a
   bowl of soup shows as 232 g. A real bowl is much heavier. The calories for one serving stay right. But if you
   weigh your bowl and type the grams, the app counts too much.
4. **"Serves 4 to 6" becomes 4.** The app takes the first number. A page that worked with 6 then shows different
   figures.

**Changes**

- **R4. Say why in the row.** "246 g drained", "900 g peeled", "17 g cube". The page's own amount stays first.
  Screen change only.
- **R5. Fixed amounts when the page gives none.** For example oil is 1 tablespoon and salt is a pinch. The phone
  decides, not the AI, so the answer is the same each time.
- **R6. Fixed UK weights for counted foods.** Onion, carrot, shallot, chilli, egg, lemon, stock cube and more. One
  source to try: the Food Standards Agency's "Food Portion Sizes" book. I have not checked its figures yet.
- **R7. The phone decides when to drain.** Only when the line says tin, can or jar. A plain "100g olives" stays
  100 g.
- **R8. Log a recipe in servings, not grams.** Half, 1, 1½, 2. Eat's card shows "1 serving", not "232 g".
- **R9. Show the page's words for servings.** "Serves 4 to 6" stays on the serving button, so you can pick.

R5, R6 and R7 change how foods are matched. The paid accuracy test must run again after them (about US$0.60, with
your yes). R4, R8 and R9 need no paid test.

## 4. The lazy score

**Found**

- Today's rule: 10, minus hands-on minutes ÷ 3, minus the things to wash up.
- The AI counts 4 to 6 things to wash up for nearly every recipe (it counts the knife, the board and the spoon).
  So 15 minutes and 5 things gives 0. The plan calls this rule a first try (open question 8).
- My recipes always lists the newest first. There is no sort.

**Changes**

- **R10. A new score.** It uses facts the phone already has, so your saved recipes get it at once, with no AI cost.
  - Start at 10.
  - Hands-on time: take off 1 for each 6 minutes (5 at most).
  - Washing up: the first 2 things are free. Take off ¾ for each one more (3 at most).
  - Ingredients: the first 6 are free. Take off 1 for each 5 more (2 at most). A pinch of spice and a "to serve"
    line do not count.
  - Choice B only: add 1 when it freezes well and serves 3 or more (one cook, several meals).
  - Never under 1. Food from the pack stays 10.
- **R11. Sort My recipes.** Newest, Laziest, Quickest. One small menu.
- **R12. Show what makes the score.** "15 min · 5 to wash · 8 ingredients" on the recipe page.
- **R13. Later: tell the AI what washing up is.** Pans, pots, trays, bowls and machines. Not cutlery, a knife or a
  board. The numbers get steadier. It needs the paid accuracy test, and only new copies get it.

The 14 test recipes with the new score (A is tonight's work only, B adds the batch point):

| Recipe | Hands-on min | To wash | Ingredients | Today | A | B |
|---|---|---|---|---|---|---|
| Overnight oats | 5 | 3 | 6 | 5 | 8 | 8 |
| One pot tomato and chickpea rigatoni | 10 | 4 | 8 | 3 | 6 | 7 |
| Spiced carrot and lentil soup | 15 | 5 | 5 | 0 | 5 | 6 |
| Chickpea curry | 20 | 4 | 11 | 0 | 4 | 5 |
| Speedy chicken curry | 15 | 5 | 12 | 0 | 4 | 5 |
| Thai green chicken curry | 15 | 6 | 10 | 0 | 4 | 5 |
| Stir-fried chicken and green beans | 15 | 6 | 11 | 0 | 4 | 4 |
| Tuna pasta bake (serves 3) | 20 | 6 | 7 | 0 | 3 | 4 |
| Sticky orange chicken | 15 | 6 | 13 | 0 | 3 | 3 |
| Curried red lentil soup | 20 | 6 | 12 | 0 | 2 | 3 |
| Tuna pasta bake (serves 6) | 25 | 6 | 8 | 0 | 2 | 3 |
| Chilli con carne | 25 | 6 | 11 | 0 | 2 | 3 |
| Red lentil soup | 30 | 5 | 12 | 0 | 2 | 3 |
| Easy chilli con carne | 30 | 5 | 13 | 0 | 1 | 2 |

## 5. Screens and flow

**Good:** five tabs with one job each. Eat gives an answer in one tap. Open, Eat shows Today beside it, Plan shows
two days and Recipes shows four new cards.

**Changes**

- **R14. Recipe page: ingredients and method first.** Today a table of figures comes before them. When you cook,
  you need the ingredients. Keep one line at the top ("264 kcal · 15 g protein") and move the table under the
  method. A warning about the figures stays at the top.
- **R15. Recipe page, phone open: two columns.** Ingredients on the left, method on the right. Today the photo
  fills the whole open screen and is cut off at the top and bottom.
- **R16. One home for foods.** Today: you add foods in Eat, you search foods in Recipes, and "My foods" is under
  Today > Me. Move "My foods" to the Recipes tab, under My recipes.
- **R17. One home for food rules.** Today "Never" is under Me > Settings and "Not keen on" is under Me > Weekly
  recipes. Put both in one row on Me: "Food rules".
- **R18. Past days belong to Today.** Today they are under Plan > "..." > Last week. Let the date on Today step
  back a day.
- **R19. Search in "Log food".** Today you tap "Type it" first. Put the search box on the Log food sheet itself.
  One tap less, and no AI.

**Seen, to check with real data:** Eat's card joined three foods that do not go together ("Muesli with 500 g
porridge oats, 160 g bread rolls"). That was made-up data. Tell me if you see this on the phone.

## 6. The look: backgrounds

**Found**

- The app is clean and calm. The time-of-day light works on Eat and Today.
- After 11:00, Plan, Shopping, Recipes and Me are one flat grey page.
- For a plain food, Eat's card shows an emoji on flat orange. It is the main picture of the app.

**Picture:** [2026-12-14-backgrounds-sketch.png](2026-12-14-backgrounds-sketch.png). It is a rough sketch on real
screenshots. A is today. B and C are the idea in two strengths.

**The idea: a worktop from above**

- **R20. A fine stone speckle on every page.** Very faint. It stops the page looking like plain paper.
- **R21. A few ingredients at the page's edges.** Herbs, a lemon, peppercorns. They tuck under the boxes, as in a
  food photo taken from above. Words never sit on them. They change with the time of day: breakfast things in the
  morning, dinner things in the evening. Every screen gets them (your rule).
- **R22. Eat's card for a plain food: the food on a plate.** The same style as the bowl picture that recipes with
  no photo have. Not an emoji on orange.

**Where the idea comes from** (from memory, I did not open these today): HelloFresh and Gousto recipe cards (the
dish in the middle, its ingredients round the edge of a plain surface). Jamie Oliver's app and books (board, linen,
crumbs). NYT Cooking and Mela (calm white pages, the photo does the work). Tide Guide stays the model for colour.

**To know before you choose**

- The sketch uses Apple's emoji for the ingredients. They are free and they match the small food pictures. Drawn
  pieces look more like a food photo, but they are more work and I must draw them.
- No photos from other people: the repository is public.
- The plan and `DESIGN.md` say "no other shadows". They change first.
- The contrast test must still pass in light and dark mode at every time of day.

## 7. Technical

- **R23. Online tests run twice for each push.** One run for the push, one for the pull request. Keep one.
- **R24. One tap test fails now and then.** `LoggingUITests.test_dr13_aSwipeDeleteCanBeUndone` (line 89). On 12
  December the same code passed in one run and failed in the other, so pull request 2 shows red.
- **R25. The screenshot tool gives a black picture for the open screen** when the simulator is closed
  (`EZFEED_DISPLAY=inner tools/show-screen.sh`). The tool must open the hinge first, or say so.
- **R26. The recipe page reads each recipe's stored lines about ten times for each draw.** No problem today. Read
  them once.
- **No app icon yet.** TestFlight needs one. The worktop idea can give it.
- `AppModel` is one large part of the code (about 4,000 lines with the files that add to it). It works. No change
  now.

**Tests today:** the full core set passes on this Mac (189 + 66 tests). I did not run the app tests in the
simulator, because nothing changed.

## 8. Your decisions

1. **BBC Good Food.** A) The phone finds ideas from it each week (R1). B) A button that opens its easy recipes in
   Safari, and you share the page back. C) Leave it: copy by hand. **My pick: A.**
2. **What "lazy" means.** A) Tonight's work only. B) Tonight's work, plus 1 point when one cook gives several
   meals. **My pick: B.**
3. **Background.** A) As it is now. B) Strewn food in soft colour. C) Strewn food in one quiet tone. **My pick: B,
   with the top corner only on the closed screen.**
4. **What to build first.** A) Your three faults: R1 to R4 and R8 to R12. B) All of it. C) Nothing yet. **My pick:
   A.** R5, R6, R7 and R13 need the paid accuracy test, so they wait for your yes.

## 9. Not done, not checked

- No change to the app, the plan or `DESIGN.md`.
- Nothing on the real phone. All screens are from the simulator with made-up data.
- No paid test and no paid hunt.
- BBC Good Food's terms for personal use: not read.
- The Food Standards Agency book's weights: not checked.
- The phone checks in `docs/phone-checks.md` are still yours.
