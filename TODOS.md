# TODOS

## Targets

### Targets and limits for people under 18

**What:** Add UK targets, daily limits and goal rules for children and teenagers, by age band.

**Why:** The first version is for adults only (CEO review, CEO-3). A person under 18 gets totals only, because the
adult limits (for example salt 6 g a day) are too high for a child.

**Context:** Postponed by the owner on 2026-12-08 (CEO review, D4 answer "A) Adults only"). Today the profile shows a
plain note and totals only for an age under 18; logging still works. To build it: take the UK Dietary Reference
Values (DH 1991, with SACN updates) by age band, the lower NHS salt limits for children (1 to 3 years 2 g, 4 to 6
years 3 g, 7 to 10 years 5 g, 11 and over 6 g; confirm on nhs.uk), and decide which goal modes a teenager may use
(rule N5 already refuses "lose some weight" under 18). Plan: `docs/designs/ezfeed.md`, Part 1, N3, N4, N5.

**Effort:** M (human team) / S (Claude Code with gstack)
**Priority:** P4
**Depends on:** The adult targets (build step 2).

## Logging

### Home Screen and Lock Screen widget

**What:** A widget that shows the current "What do I eat now?" answer and an "Ate it" button.

**Why:** Logging without opening the app cuts daily effort, which is the main reason people stop using food apps.

**Context:** Postponed by the owner on 2026-12-08 (CEO review, CEO-5, D6 answer "B) Put it on the to-do list for
later"). Build it after two weeks of real use, shaped by the shortcut the owner uses most. Copy Little Log's widget
(`~/Feeding-Tracker/Widgets/FeedingWidgets.swift`, `Shared/FeedIntents.swift`, `Shared/LastFeedWidgetView.swift`).
iOS refreshes widgets on its own schedule, so the answer can be a little behind; a tap opens the live answer.

**Effort:** M (human team) / S (Claude Code with gstack)
**Priority:** P3
**Depends on:** "What do I eat now?" (build step 2) and two weeks of real use.

### Log food by voice with Siri

**What:** "Hey Siri, log in EZFeed: ..." passes the words to Type it, and Siri shows the items to confirm.

**Why:** Hands-free logging, without opening the app.

**Context:** Postponed by the owner on 2026-12-08 (CEO review, CEO-7, D8 answer "B) Put it on the to-do list for
later"). Decide after two weeks of real use, together with the widget. The Type it box already takes voice through
the keyboard microphone. Copy Little Log's Siri actions (`~/Feeding-Tracker/Shared/SiriChoices.swift`,
`Shared/SiriText.swift`). Needs signal, like Type it (N12).

**Effort:** S (human team) / S (Claude Code with gstack)
**Priority:** P3
**Depends on:** Type it (build step 6) and two weeks of real use.

## Design

### Basic accessibility rules

**What:** VoiceOver (the iPhone screen reader) names for every button, ring and bar; the order VoiceOver reads Today;
a tap area of at least 44 points for every control; support for Reduce Transparency; a contrast check of every text
colour on the time-of-day glow.

**Why:** Needed if anyone else uses the app, if the owner's needs change, or before any App Store release.

**Pros:** Nothing is lost by waiting; about half a day with Claude Code once the screens exist.

**Cons:** One more item on the list. Adding VoiceOver names later means touching every screen once more.

**Context:** Postponed by the owner on 2026-12-08 (design review, DR-23: "We don't need to worry about accessibility
for now. I have no special needs."). The to-do note was approved separately ("A) Add to the to-do list"). Two related
rules are already in the plan and stay: Reduce Motion wins (DR-17) and very large text stacks (DR-22). Glow
readability is checked on the phone by build task T14 (DR-19). Plan: `docs/designs/ezfeed.md`, "Design rules",
"Accessibility rules".

**Effort:** M (human team) / S (Claude Code with gstack)
**Priority:** P4
**Depends on:** The screens being built (design review tasks T3 to T8).

## Builder tools

### Rule-ID drift check

**What:** A small check that fails when a rule ID in the plan (N3, E38, DR-17 and so on) has no code comment and no
test name that starts with it, or when code names a rule ID that the plan does not have. It searches `EZFeedCore`,
`App` and `ShareExtension`.

**Why:** Rule IDs in code (DX10) let a new Claude Code session find where each rule is kept by one search. Over time,
rules change and IDs go stale. A check stops a rule from losing its code without anyone noticing.

**Pros:** Catches a dropped or renamed rule at once. Runs in a second.

**Cons:** Needs a list of which rules must have code (some rules are wording only). A false alarm costs a minute.

**Context:** Approved in the developer-experience review on 2026-12-08 (DX17, D92, automatic answer A under the
owner's ruling D16). Until then, build task DX-T6 checks each step by hand with
`grep -rn "<rule ID>" EZFeedCore App ShareExtension`. Plan: `docs/designs/ezfeed.md`, "Developer experience review",
"NOT in scope (DX review)".

**Effort:** S (human team) / S (Claude Code with gstack)
**Priority:** P3
**Depends on:** Build step 5 (enough rules in code to make the check worth it).

## Recipe copy

### Small faults seen in the accuracy tests

**What:** Three faults that change no figure, seen in runs 4 and 5 (9 Dec 2026, `docs/status.md`), and one that
does (run 8):
1. A page-figure "fix" that changes nothing ("salt 1.0 g → 1.0 g: page prints salt, not sodium") is kept and shown as
   a fix. Drop a figure fix whose value equals the printed one (`RecipeActions.applyCheck`).
2. The AI can add a line that repeats part of a serving line ("naan bread, to serve" next to "plain yogurt and naan
   bread, to serve"). It never counts, but the recipe shows naan twice. Drop an added line that is only for serving.
3. Sonnet sometimes answers a recipe check with no line answers at all (3 of 26 checks). The check refuses it and
   the app's retry (N12) fixes it on the next try, at the cost of one more request. Find why: the answer shape, the
   prompt, or the request size.

**Why:** 1 and 2 make the screen say "1 fix" or show a line twice for nothing. 3 costs money and delays a recipe.

**Pros:** Small, phone-side changes for 1 and 2.

**Cons:** Each change to these paths needs a paid accuracy test (about US$0.35, owner's yes first; DX13, DX14).

4. "2 sweet potatoes, scrubbed" counts as bought less peel, but a scrubbed vegetable keeps its skin. Add "scrubbed"
   to the words that count all of the weight (`IngredientLine`, beside "unpeeled" and "skin on"). Run 8's curried
   lentil soup passed by only 0.5 kcal because of this (358.4 against a bar of 357.9).

**Context:** First baseline `3e3b30d`, now `5f8ae55` (`docs/eval.md`). Do 1, 2 and 4 together, so one paid run
covers them all.

**Effort:** S (human team) / S (Claude Code with gstack)
**Priority:** P2
**Depends on:** Nothing.

### Credit the food sources on screen

**What:** A "Sources" line on the Me screen that credits each food data source with its licence: CoFID 2021 (Open
Government Licence v3.0), USDA FoodData Central (public domain), the Australian Food Composition Database (FSANZ,
its own licence based on CC BY-SA 3.0 Australia, with its "limitation of data" and "Australian data" statements),
and Open Food Facts (ODbL).

**Why:** Each data file in the public repository carries its licence today, but the app shows none. FSANZ's terms ask
for credit "in a manner reasonable to the medium".

**Effort:** S / S
**Priority:** P2
**Depends on:** Nothing.

### Thai foods from Thailand's own food table

**What:** Ask the Institute of Nutrition, Mahidol University, by email for written permission to copy about 10 rows
of the Thai Food Composition Database (v3, Aug 2025) into this non-commercial open-source app, with credit. If they
agree, add galangal, kaffir lime leaf, palm (coconut) sugar, coriander root and Thai basil from it.

**Why:** It is the only source found with lab figures for nearly every Thai ingredient. Its terms say "All rights
reserved", so copying needs permission (research of 9 Dec 2026; the owner chose option C without it for now).

**Effort:** S / S (after the reply)
**Priority:** P3
**Depends on:** The owner sending the email.

### UK packet search for typed meals

**What:** Offer "Search UK packets" for a typed meal's item that comes back "none" (E39), as the recipe line sheet
does since 9 Dec 2026.

**Effort:** S / S
**Priority:** P3
**Depends on:** The owner's use of the recipe packet search.

### More BBC Good Food lists when the three run dry

**What:** Add more of the site's own lists to `SiteIdeas.lists` (N17), or read each list's next pages.

**Why:** The phone reads three lists of about 65 recipes in all and keeps 3 a week. After about 5 months they may give
nothing new. Then "New this week" shows no BBC Good Food idea and says nothing.

**Effort:** S / S
**Priority:** P3
**Depends on:** The owner's use of the BBC Good Food ideas.

## Completed
