# Recipe accuracy test (ENG-T20, DX-T7)

The test copies 14 saved recipe pages through the real recipe copy: the page reader, the AI check (Claude Sonnet
5.5), the line matching (Claude Haiku 5.5 for text-only pages) and the UK food table. Then it compares the app's
figures with the pages' own figures and with 3 dishes worked out by hand. It runs in the simulator with the
development key from `Config/Local.xcconfig`.

**It costs money.** Expected cost: about US$0.40 a run (14 recipe checks; runs 2 to 5 cost US$0.32 to US$0.36 for 13). It never runs in a normal test run.

## The rules (DX13, DX14)

- Run it only after the owner says yes, with a dollar cap (default US$1, at most US$5).
- The yes is used once. The runner moves the yes file away before it sends anything. A second run needs a new yes.
- Before each request, the cap is checked against that request's worst-case cost (2 characters a token, plus 2,000
  tokens, plus the request's full answer limit). A request that could pass the cap is not sent. The run stops and
  prints `EVAL_CAP: ...`.
- Run it again after any change to a path in `tools/eval/paths.txt`: the recipe reader, matching, the food table,
  the prompts and answer checks, the model IDs, the AI gateway and transport, and `project.yml` (the Claude package
  version). `tools/eval/run.sh --changed` lists what changed since the last baseline.

## How to run it

```bash
# 1. The owner says yes and names the cap. Then:
echo "cap 1.00" > Private/eval/yes
# 2. Run (about 5 to 10 minutes; it shuts the simulator down at the end):
tools/eval/run.sh
```

The runner prints the spend, one line per recipe and `figures: PASS` or `figures: FAIL`. The full result is
`Private/eval/results/<time>.json`: each recipe's lines (with the food and grams chosen), method, fixes and verdict.

## Pass bar (Success Criteria, E11)

- Figures (checked by the test): worked-out calories and protein per serving within 15% of the page's figures
  where the page gives them; the 3 hand-worked dishes within 15% for energy, protein, salt and fibre, and 25% for
  iron and vitamin C.
- By eye, from the result file: every ingredient line and method step matches the page, and every fix the AI
  reported is real.
- Owner's choice B (9 Dec 2026): a page figure that the page's own ingredient list cannot give is listed in
  `list.json` as `pageDiffers`, with the reason. Each run still compares and prints it ("out, page differs (...)"),
  but it does not fail the run. Every other figure must pass. Today: Jamie Oliver's chickpea curry (energy and
  protein: its own list gives about 90 kcal, not 149), BBC Good Food's overnight oats (energy and protein: the page
  counts milk, not "water (or milk)"), BBC Good Food's chilli (energy: its figure fits about 12% fat mince; the app
  counts "lean mince" as 5% fat, as UK shops sell it and the owner buys it; BBC Food's chilli, also lean mince,
  matches CoFID's extra lean exactly), and (owner, after run 4) Jamie Oliver's sticky orange chicken (energy:
  the page leaves out its 50 ml brandy, which the method flames "if you like"; the app counts it).
- A recipe check that does not finish is tried again, up to 3 tries, as the app does (N12); the result says
  "copied after N tries".

## Inputs

Saved copies of public recipe pages, kept out of git in `Private/eval/pages/` (E22). `Private/eval/list.json`
names each file, its link and, for the 3 hand-worked dishes, the expected values per serving. The runner records a
hash of the list and the pages, so each baseline names its exact inputs.

| Site | Recipe |
|------|--------|
| BBC Good Food | Chilli con carne (`/recipes/chilli-con-carne-recipe`), Thai green chicken curry (`/recipes/thai-green-chicken-curry`; added 9 Dec 2026 after the phone test, for the Australian and US foods) |
| BBC Food | Easy chilli con carne (`chilliconcarne_67875`), Red lentil soup (`redlentilsoup_71472`), Curried red lentil soup (`curried_red_lentil_soup_32770`) |
| Jamie Oliver | Sticky orange chicken, Chickpea curry |
| Waitrose | Stir-fried chicken & green beans |
| Mob | Speedy chicken curry, One-pot tomato pasta |
| Olive | Tuna pasta bake |
| BBC Good Food (hand-worked) | Spiced carrot & lentil soup, Tuna pasta bake, Overnight oats |

Hand-worked dishes: every ingredient has a fixed amount. Each line was matched by hand to a UK food table (CoFID
2021) entry and summed; the choices and reasons are in `Private/eval/hand-worked-inputs.json`, the results in
`Private/eval/hand-worked.json`. Assumptions: drained can weights (tuna 112 g, sweetcorn 260 g), salted butter,
semi-skimmed milk, one 10 g stock cube a litre, "a drizzle of honey" as 7 g, almonds for almond butter, mixed
berries as half raspberries and half blueberries, a large handful of parsley as 20 g (the app's fixed herb weight,
owner's choice A after run 4; it was 10 g, so the tuna bake's vitamin C went from 15.63 to 18.79 mg), and the oats'
pinch of salt from the method. The pinch is
0.375 g, a sixteenth of a 6 g teaspoon (NHS), the same as the app (owner's choice C, 9 Dec 2026; it was 0.3 g
before, so the oats' salt went from 0.36 g to 0.43 g and the inputs hash changed).

To rebuild the inputs on another Mac: save each page above from Safari (Waitrose and Tesco refuse plain downloads),
then rebuild `list.json` with the same file names. A page that has changed since gives a different input hash.

## Baselines

Last baseline: `0b682d4` (14 December 2026, run 13). When a run passes, put its revision here in backticks.

| Date | Revision | Inputs | Spent | Figures | By eye |
|------|----------|--------|-------|---------|--------|
| 9 Dec 2026 | `3e3b30d` | `f887019c2f80d2d0` | US$0.36 (15 requests) | PASS | lines and steps match all 13 pages; no wrong fix; 6 "no change" salt notes; 1 extra "naan bread, to serve" line (not counted) |
| 9 Dec 2026 | `5f8ae55` | `266098fed93c0e74` | US$0.35 (14 requests) | PASS | lines and steps the same as run 7 on all 14 pages; no wrong fix; 8 salt notes; 1 fat figure marked unclear (orange chicken: fat equals saturates); 1 extra "naan bread, to serve" line (not counted) |
| 10 Dec 2026 | `02b900e+changes` | `266098fed93c0e74` | US$0.34 (14 requests) | PASS | names, lines and steps the same as run 8 on all 14 pages; no wrong figure or line from a fix; 1 page salt figure marked unclear (orange chicken: the page's data says sodium where the page prints salt) |
| 14 Dec 2026 | `4823779` | `266098fed93c0e74` | US$0.36 (15 requests) | PASS | names, lines, steps and servings the same as run 9 on all 14 pages; 8 fixes, all real (8 salt notes; 2 read against the saved pages); fresh beans 300 g and 100 g as on the page; the pinch of salt 0.375 g |
| 14 Dec 2026 | `0b682d4` | `266098fed93c0e74` | US$0.35 (14 requests) | PASS | names, lines, steps and servings the same as run 9 on all 14 pages; 7 fixes, all real (6 salt notes; 1 fat figure marked unclear, orange chicken: fat equals saturates); the washing up is 1 to 4 things (run 9: 3 to 6) |

Runs 12 and 13 in detail: the first passes after the review of 14 December 2026 (fixed amounts N19, fixed weights N20,
draining N21, the washing-up words N18). Run 13 differs from run 12 only in the AI's hint for the washing up. Both:
hand-worked dishes 18 of 18 figures within the bar; no page calories out without a `pageDiffers` reason (run 12: 9
within 15%, 3 explained; run 13: 8 within, 4 explained, the oats at 293.6 kcal against the page's 348, which counts
milk); 2 Mob pages print none. Run 12 took a second try on one check (the answer skipped 13 of 14 lines); run 13 took
none. 3 "to serve" lines have no food (soured cream, mixed sides, sticky rice): such a line is never counted (N2). The
amounts that differ from run 9 are the fixed ones: 1 large onion 216 g, a garlic clove 3 g, oil with no amount 14 g, a
pinch of salt 0.375 g.

Run 9 in detail: hand-worked dishes 18 of 18 figures within the bar; page calories within 15% on 9 of 9 compared (3
more outside it, each explained by `pageDiffers`; 2 Mob pages print none). The curried red lentil soup counted 500 g of
sweet potato (run 8: 425 g), so 374.9 kcal against the page's 421.

Run 8 in detail: hand-worked dishes 18 of 18 figures within the bar; page calories within 15% on 8 of 8 compared
(4 marked `pageDiffers`, 2 Mob pages print none). Close: the curried red lentil soup, 358.4 kcal against a bar of
357.9 (page 421). The app counts "2 sweet potatoes, scrubbed" as bought less peel, but scrubbed ones keep their skin
(`TODOS.md`).

Run 5 in detail: hand-worked dishes 18 of 18 figures within the bar; page calories within 15% on 7 of 7 compared
(4 marked `pageDiffers`, 2 Mob pages print none); 2 checks took a second try (the answer skipped every line).

Runs that did not pass (kept for the record; causes in `docs/status.md`, 9 December 2026):

| Date | Revision | Inputs | Spent | Figures | Main cause |
|------|----------|--------|-------|---------|------------|
| 9 Dec 2026 | `695107e` | `3eccafa7b2ce63cd` | US$0.33 | FAIL | short lists missed the main foods |
| 9 Dec 2026 | `9977ea8` | `3eccafa7b2ce63cd` | US$0.34 | FAIL | tins, made-up stock, lean mince, nut butter |
| 9 Dec 2026 | `7d4ee43` | `a1f063b37e08e1ac` | US$0.34 | FAIL | 3 page figures the pages' own lists do not give; oats fibre unknown |
| 9 Dec 2026 | `bfc5ed1` | `7be9f8bdada6bffd` | US$0.32 | FAIL | pinch sent as "0 g"; a serving line split and counted; AI choices varied |
| 9 Dec 2026 | `3926994` | `266098fed93c0e74` | US$0.35 | FAIL | the AI gave "nut butter (we used almond)" no food (run 5: peanut butter); the oats missed 3 hand-worked figures |
| 9 Dec 2026 | `a7036f1` | `266098fed93c0e74` | US$0.36 | FAIL | the AI wrote almond butter as "usda-168588", not "cofid:usda-168588", so the oats counted no nut butter; 2 sweet potatoes guessed 400 g (runs 2, 4, 5, 6: 500 g), soup 353 against 421 |
| 14 Dec 2026 | `9b1bbe8` | `266098fed93c0e74` | US$0.37 | PASS, by eye FAIL | run 10: "100g green beans" with a boiled food counted as 250 g (the dried-beans yield); the pinch in "salt and freshly ground black pepper" lost 15% as a trimmed pepper |
| 14 Dec 2026 | `19c9b78` | `266098fed93c0e74` | US$0.37 | PASS, by eye FAIL | run 11: "300 g pack extra fine beans" got no food: the line was still weighed "dry" for its short list, so "Beans, green, raw" was not offered |
