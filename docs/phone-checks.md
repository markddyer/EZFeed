# Phone checks for build steps 3 to 7

Things to try on the phone (EZFeed Dev) over the next few days. Tick each one when it works. If one goes wrong, tell
Claude which one and what you saw. Claude can read the app's own log on the phone (not your food log or photos).

Written 12 December 2026. Steps 3 to 7 are built and tested on the Mac; these checks are the last part of each step.

## Step 3: barcodes and label photos

- [ ] **Scan a packet.** Eat > Log food > Scan, then point at a barcode. The food shows with "Saved to My foods".
- [ ] **A packet the scan does not find.** Photograph its nutrition table, then its ingredients. The food shows with
  its values. Get close, so the table fills the screen.
- [ ] **A label that can't be read.** If it says "Can't read the label.", tap "Photograph again" and try once more.
  Tell Claude if the second photo fails too.

## Step 4: copying a recipe

- [ ] **Copy a recipe from a UK site.** Recipes > Paste a link, paste it, then Copy recipe. The recipe shows with
  its own photo and its values per serving.
- [ ] **Search UK packets.** In a copied recipe, tap one ingredient line, then Search UK packets. Pick a packet for
  that line.
- [ ] **Share from Safari.** Open a recipe page in Safari, tap Share, then EZFeed. Open EZFeed: the recipe is there.

## Step 5: the week plan and the shopping list

- [ ] **The Plan tab.** Look at it with the phone closed, then open.
- [ ] **Swap.** Tap Swap on a meal. You get three choices, then a line with Undo.
- [ ] **Shopping list to Reminders.** Shopping > Add to Reminders. The list shows in the Reminders app.
- [ ] **Sunday's plan.** After Sunday 18:00, Plan shows next week.
- [ ] **"Move to fridge".** When a frozen portion is planned, a notice says when to move it to the fridge.

## Step 6: typed meals and the fridge photo

- [ ] **Type a real meal.** Eat > Log food > Type it, then "Read this meal". Check each food, then log the meal.
- [ ] **Type a meal with no signal.** Turn on Airplane Mode, then type a meal. It waits on Today. Turn Airplane Mode
  off: it is read.
- [ ] **Ideas from my fridge.** Take one photo of the inside of your fridge. You get the foods found and up to
  3 ideas.

## Step 7: the weekly recipe hunt

- [ ] **The first hunt by the timer.** After Sunday 13 December, 16:10, Recipes > "New this week" shows new ideas,
  each with its own photo.
- [ ] **Save an idea.** Tap one, then save it. It is copied and checked, like a recipe from a link.

## The review's changes (14 December 2026)

These need the new build on the phone first. Ask Claude to put it there.

- [ ] **BBC Good Food ideas.** Recipes > "New this week" shows up to 3 ideas from BBC Good Food, each with its photo.
  Me > Weekly recipes has a "BBC Good Food" switch.
- [ ] **A list page.** Paste a link to a page of many recipes. It says "No recipe on this page".
- [ ] **Why an amount differs.** In a copied recipe, a tin's line says "drained" and an onion's line says "peeled".
- [ ] **Servings.** Log a recipe from Eat. You pick ½, 1, 1½ or 2 servings, not grams.
- [ ] **Sort My recipes.** Recipes > My recipes has a menu: Newest, Laziest, Quickest.
- [ ] **The lazy score.** Open a recipe: the score has its facts under it (minutes, things to wash, ingredients).
  Tell Claude about a score that looks wrong.
- [ ] **The recipe page.** Ingredients and method come first. Phone open: ingredients left, method right.
- [ ] **My foods.** It is on Recipes now. "Food rules" (Never, Not keen on) is in Me.
- [ ] **Past days.** On Today, the arrows by the date show the 6 days before.
- [ ] **Search in Log food.** Eat > Log food has a "Search foods" box.
- [ ] **The stone and the food (DR-41, DR-42).** Every page is stone with food on it: fruit in the morning, tomatoes
  and lemons at midday, garlic and onions in the evening. Look in light mode and in dark mode, phone closed and open.
  The food must look as if it lies on the stone.
- [ ] **Words and food.** Scroll Shopping and Recipes slowly. No word stands on food or on a small bit.
- [ ] **Smooth scroll.** Scroll Today, Plan and Shopping fast. Tell Claude if the page moves in jumps (the simulator
  cannot show this).
- [ ] **The cards (DR-44).** The cards are a little see-through. Tell Claude if any word in a card is hard to read.
- [ ] **No sharp line (DR-45).** Phone open, Eat: no line beside "Log food", and the stone shows behind it. Scroll a
  long page: the rows fade out above the bottom buttons. Tell Claude if a scroll moves in jumps.
- [ ] **Light or dark (DR-46).** Me > Settings > Appearance: "Light" and "Dark" each change the whole app at once, and
  stay after you close the app. "Auto" follows the phone again.

## Already known (no need to report)

- In the laptop pose, the fold cuts the meal card's second line until you scroll.
- How long a week's plan takes: Claude reads it from the app's log (`WEEK_PLANNED`).
