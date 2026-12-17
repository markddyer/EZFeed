# EZFeed

EZFeed is a personal iPhone Duo app for easy, healthy food for one UK adult: it logs food, knows UK nutrition
targets and limits, plans the day and week, answers "What do I eat now?", copies recipes from UK sites with an AI
check, and runs a weekly AI recipe hunt. SwiftUI, Swift 6, iOS 27.1, SwiftData with iCloud sync. The owner is not
a working engineer: ask him questions in plain words (global rules).

**Current step:** build steps 1 and 2 done; the owner's Apple and Anthropic set-up done 9 Dec 2026.
Step 3 (barcode and label photo) built on 9 Dec 2026; its phone checks are left. Step 4 (recipe copy) built on 9 Dec
2026; the paid accuracy test passed, last on 14 Dec 2026 (baseline in `docs/eval.md`); the phone checks are left. Step
5 (week plan and shopping list) built on 10 Dec 2026; its phone checks are left. Step 6 (typed meals and fridge photo)
built on 10 Dec 2026, checked with recorded answers only; its phone checks are left. Step 7 (weekly recipe hunt) built
on 10 Dec 2026; the owner turned the hunt on on 11 Dec 2026 (first timed run 13 Dec, 16:00). It is the last build step in
the plan. Design T16 (compare with the approved pictures) done on 11 Dec 2026; the owner said it looks right on the phone.
Five tabs (DR-31, the owner's choice A) built on 11 Dec 2026; the same day the time-of-day colours came back, the
recipes show their own photos (DR-32) and "New this week" shows only whole cards (DR-33).
The app review of 14 December 2026 (`docs/reviews/2026-12-14-app-review.md`, R1 to R26; the plan's "Changes after the
owner's review") was built the same day: N17 to N21, DR-35 to DR-43, E62, E63, DX19. The same day the look changed again with the owner, by
eye: real-looking stone and food on every page (DR-41, DR-42) and frosted boxes (DR-44). The plates for Eat's card
(DR-43) are not made yet: the card shows the emoji. Also that day, from the owner's phone: no band behind pinned
buttons (DR-45) and a light or dark choice in Me > Settings (DR-46).
The phone checks left for steps 3 to 7: `docs/phone-checks.md`. History and progress: `docs/status.md`.

## Read first

- The plan: `docs/designs/ezfeed.md` (about 440 KB; read it in parts with offset and limit). Map:
  `grep -n "^## \|^### " docs/designs/ezfeed.md`. The current rules are in "Recommended Approach": "Parts" (1-9),
  "Nutrition, safety and data rules" (N1-N16), "Screens", "Look and colour", "Design rules". The review sections
  after it explain why. Find any ID with `grep -n "E38" docs/designs/ezfeed.md`.
- What to build next: "Build order with task IDs" in the plan maps every task (CEO T1-T7, design T1-T17, ENG-T1 to
  ENG-T22, DX-T1 to DX-T10) to build steps 0-7. Each task has Files and a Verify line.
- `DESIGN.md`: the look (colours, type, spacing, shared parts, words). `TODOS.md`: work for later.
- `~/.claude/reference/iphone-duo.md` before any layout work (five Safari widths do not apply: this is an app; read
  its sizes, poses and bar sections).

## Hard rules

- The repository is public. Never commit personal data: made-up data only in screenshots, tests and fixtures.
- Never commit `Config/Local.xcconfig` (team ID and keys) or `Private/` (real pages, photos, live-test results; E22).
- The commit guard must be on in every copy: `git config core.hooksPath .githooks` (E21; `tools/doctor.sh` checks).
- The profile and the stored food log never leave the phone and iCloud; an AI request carries one item only (N10).
- No AI answer acts without the owner's tap (E19). Lines the owner set are never overwritten by AI (E3).
- iCloud data only grows: add fields, never rename or delete (E26).
- Anthropic's `ClaudeForFoundationModels` (exactly 0.2.3) is the only outside library. Model IDs live only in
  `App/AI/AIModels.swift`.
- `EZFeedRules` never imports `EZFeedAI` (E51; the build fails if it does).
- Screen words: as few as possible, one line, never more than 8 words; no explainer text (DR-30, `DESIGN.md`).
- Never delete or reset the owner's data automatically (DX15).

## Layout

- `EZFeedCore/`: Swift package, Foundation only, tested on Linux. `EZFeedRules` (food rules) and `EZFeedAI` (AI
  request shapes and answer checks).
- `App/`: the app. `App/Design/` (colours, type), `App/AI/` (models, App Attest; the AI gateway from step 3),
  `App/Dev/` (EZFeedDev only: sample flags, the styles page).
- Five tabs (DR-31), one job each: Eat, Today, Plan, Shopping, Recipes. Me opens from Today; "My foods" opens from
  Recipes, and Me has "Food rules" (both lists, DR-39). Today's arrows show the 6 days before (DR-40); Plan has no
  "Last week". The colours follow the time of day (DR-32), set once by `followsTheDay` (`App/Design/Place.swift`); a
  screen never names a page or box colour. Food pictures: `App/Design/FoodPicture.swift`.
- The page is a stone worktop (DR-41): `App/Design/Worktop.swift` draws a photograph of stone (`WorktopStone`) and
  three tiles of grain (`WorktopGrain`) in every `dayPage()`. Food lies on it (DR-42; `Strewn`, `FoodOnStone`): a group
  in the screen's top right corner, a group in the bottom left corner and small bits, for morning, midday and evening,
  each with a dark-room picture for dark mode ("lay-<time>-top", "lay-<time>-corner", "lay-<time>-crumbs-1" to "-8").
  Words never stand on food: every word with a `textRole` on the bare page tells the page where it stands. Boxes are
  frosted glass (DR-44; `BoxBack`, `surface()`). `tools/worktop/README.md` says how to make every picture; run the look
  tests (`PlaceTests`, `WorktopPictureTests`) after any change. Eat's plates (`PlatePictures`, DR-43, "plate-<kind>")
  show only when their pictures are in `Assets.xcassets`.
- Pinned bottom buttons have nothing behind them (DR-45): `pinnedBottom()` or a bar in `safeAreaInset(edge: .bottom)`,
  never with `.background(.page)`. The page's rows fade out above them (`fadesAtFoot()`, `FootFade`; `PageColumn` does
  it by itself). Mark the buttons with `pinnedBand()`. Light or dark (DR-46): `Appearance` (`App/Design/Appearance.swift`),
  kept on the phone with `@AppStorage`, set for the whole app in `RootView`, chosen in Me > Settings.
- `App/Screens/` (`EatView`, `TodayView`, `PlanView`, `ShoppingView`, `RecipesView`, `MeView`, `MyFoodsView`; `DayParts`
  holds the rings and lists; Check and log, Type it, first run, the plan's parts, Swap;
  `Words.swift` and `PlanWords.swift` hold the screen words), `App/Week/` (`EatNow`: which meal Eat shows; makes, changes and saves the week's plan;
  cooked batches; shopping list; the Planner's rules are in `EZFeedRules/Planner/`), `App/Store/` (SwiftData
  records), `App/Meals/` (typed meals, also waiting ones; the fridge photo), `App/Hunt/` (the weekly
  hunt's key, requests, reader and screens; `SiteIdeasReader.swift`: the phone finds BBC Good Food ideas with no AI,
  N17, rules in `EZFeedAI/SiteIdeas.swift`), `App/Recipes/` (a recipe's page and actions; `Servings.swift`: amounts
  in servings, DR-37; `RecipeSort.swift`: the sort and the lazy score's words, DR-35), `App/Health/` (read only), `App/Me/` (reminders, expiry line, use check).
- `AppTests/`: app tests in the simulator. `UITests/`: tap-through tests. `Schema/ezfeed-schema.json`: every stored
  field (add only, E26; a test checks it). `tools/`: doctor, show-screen, hunt and eval. `Config/`: build settings.
- `project.yml`: XcodeGen. Never hand-edit `EZFeed.xcodeproj` (it is generated and gitignored).
- Two versions (E24): EZFeed (real data, TestFlight; `com.tracker.ezfeed`) and EZFeedDev (testing;
  `com.tracker.ezfeed.dev`, "EZFeed Dev"), side by side. Only EZFeedDev has sample data and launch flags.

## Commands

Start here (the three-step start, DX4):

```bash
tools/doctor.sh                                  # "doctor: ready for the simulator", or one fix line per gap
swift test --package-path EZFeedCore             # core tests (macOS; CI also runs them on Linux)
tools/show-screen.sh today                       # builds EZFeedDev, saves build/screens/today.png
```

- Project: `xcodegen generate` after any change to `project.yml` or after adding files.
- Builds, no signing: `xcodebuild build -project EZFeed.xcodeproj -scheme EZFeedDev -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet`
  (and `-scheme EZFeed`).
- App tests: `xcodebuild test -project EZFeed.xcodeproj -scheme EZFeedDev -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -derivedDataPath build/dd DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual`
  runs the app tests and the UI tests (one suite: add `-only-testing:EZFeedAppTests/SampleLaunchTests`; UI tests
  only: `-only-testing:EZFeedUITests`).
- A test build says a new `EZFeedRules` name does not exist, but `swift test` passes: an old module from a generic
  build is in the way. Delete `build/dd/Build/Products/Debug-iphonesimulator/EZFeedRules.swiftmodule` and build again.
- Screens with made-up data (EZFeedDev only): `tools/show-screen.sh <eat|today|plan|shopping|recipes|me|styles|aiUse|recipe>
  [flags]`. Plan, shopping, recipes and recipe start with the made-up week. Flags:
  `-sampleData day|week|empty|kitchen`, `-aiRecorded`, `-clock 2026-12-08T08:30`. Settings: `EZFEED_LOOK=dark`,
  `EZFEED_TEXT=accessibility-extra-extra-extra-large`, `EZFEED_DISPLAY=inner`, `EZFEED_SIM="iPhone 18 Pro"`. The
  default simulator is the iPhone Duo, closed (outer screen). A bad flag prints `SAMPLE_FLAG_BAD` and its fix. In zsh
  pass flags as an array (`ARGS=(...)`, then `"${ARGS[@]}"`). `EZFEED_DISPLAY=inner` needs the simulator open first
  (Device Hub's "Open" button; no command opens the hinge): a closed one prints `SHOW_SCREEN_CLOSED` (DX19).
- Tests: narrow while working, the full set before a push, and always say which you ran (global rules). The full
  set today: core tests plus app tests.
- Real phone (EZFeed Dev on the owner's Duo since 9 Dec 2026; `xcrun devicectl list devices` gives the device id):
  Xcode has no signed-in account ("No Accounts"), so sign with the App Store Connect key named in
  `Config/Local.xcconfig`: `xcodebuild build -project EZFeed.xcodeproj -scheme EZFeedDev -destination 'id=<device id>'
  -derivedDataPath build/dd -allowProvisioningUpdates -authenticationKeyPath
  ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8 -authenticationKeyID <ASC_KEY_ID>
  -authenticationKeyIssuerID <ASC_ISSUER_ID>` (a new phone also needs `-allowProvisioningDeviceRegistration`), then
  `xcrun devicectl device install app` and `xcrun devicectl device process launch --terminate-existing
  com.tracker.ezfeed.dev`. Add `--console --environment-variables '{"OS_ACTIVITY_DT_MODE":"YES"}'` to see the app's
  log lines (`ai: attest ok`). The phone must be unlocked. Never print the key values.
- TestFlight (not yet run for EZFeed; copy the steps from Little Log, the owner's other app):
  full tests, push, CI green, raise `CURRENT_PROJECT_VERSION`, archive, export with the App Store Connect key from
  `Config/Local.xcconfig`. Before the first upload: an app icon (none yet).
- **Rollback (DX-T10, tested 8 Dec 2026, `AppTests/StoreVersionTests`):** an older build opens a newer build's store
  and keeps every field it knows, but it moves the store down to its own version: **values in fields the newer build
  added are lost**, and come back empty when the newer build returns. So: (1) fix forward with a new build when you
  can; (2) roll back only to a build with the same stored fields (`git diff <old>..<new> -- Schema/`); (3) if you
  must roll back past an added field, tell the owner first which values will be lost. A store that will not open
  shows "Can't open your data. Nothing deleted." and is left as it was (DX15). The iCloud copy was not tested.
- **Run every signing build, export and upload outside Claude's sandbox:** inside it, Xcode's sign-in is hidden.

## AI

- Paths: `App/AI/` and `EZFeedCore/Sources/EZFeedAI/` (from step 3: the gateway, prompts, request shapes, checks).
- Phones use App Attest with `CLAUDE_CLIENT_ID` (no key in the app; started at launch, E53). The simulator uses
  `CLAUDE_DEV_API_KEY` from `Config/Local.xcconfig`. Sample mode never calls AI.
- The weekly hunt (ENG-T18, N13 route 2, owner's choice C): an agent on Anthropic's scheduled service (Managed Agents),
  not through `ClaudeForFoundationModels`. `tools/hunt/hunt.py` sets it up (`create`, `update`, `status`, `result`: free;
  `run` costs money and needs the owner's yes in `Private/hunt/yes`; the phone shows its ideas on any
  day). After a change to `tools/hunt/prompt.txt` or `Hunt.sites`, run `update`. The app reads `HUNT_DEPLOYMENT_ID` from
  `Config/Local.xcconfig`; without it the hunt has no row in Me. The owner's key is in the phone's Keychain only: never
  in the app, the repository or a message. The phone pauses and starts the service; a run stops at US$0.50. Free check of the app's own requests on the real
  service: `TEST_RUNNER_EZFEED_HUNT_LIVE=1` with `-only-testing:EZFeedAppTests/HuntFlowTests`.
- The accuracy test (ENG-T20, DX-T7; `docs/eval.md`) costs money (about US$0.60): run it only after the owner's
  yes, with the owner's cap written to `Private/eval/yes` (`cap 1.00`), then `tools/eval/run.sh`. The yes is used
  once. Run it again after any change to the paths in `tools/eval/paths.txt` (recipe reader, matching, food table,
  prompts and checks, model IDs, gateway, transport, `project.yml`); `tools/eval/run.sh --changed` runs the
  `git diff --stat <last baseline> -- <paths>` check (DX13, DX14). Inputs: `Private/eval/` (gitignored).
- Error codes for the AI job log (DX11, DX-T4; `EZFeedCore/Sources/EZFeedAI/AIErrorCode.swift`). The package reports
  429 and 529 alike ("status not given") and keeps the request ID only in its error text. Each try writes one
  `ai:` line: Console (subsystem `EZFeed`, category `ai`), EZFeedDev's log file, and the job log
  (`Application Support/AI/ai-job-log.jsonl`, 400 days; Me > AI use sums it).

  | Code | When | What happens / fix |
  |------|------|--------------------|
  | `AI_NO_SIGNAL` | no network, or an error with no status | tried again when signal returns |
  | `AI_TIMEOUT` | the package timed out | the job's N12 row |
  | `AI_ATTEST` | App Attest failed, or 401/403 | check `CLAUDE_CLIENT_ID` and the integration's bundle IDs |
  | `AI_BUDGET` | spend limit or credit balance words | AI paused until the date given (else the 1st) |
  | `AI_BUSY` | 429/529, or 500 | waits 30 s, 2 min, 10 min, then the N12 row |
  | `AI_BAD_ANSWER` | refused, cut off, unreadable, or 400/404/413 | nothing saved; look at the prompt if it repeats |
  | `AI_CHECK_FAILED` | the answer failed `EZFeedAI`'s checks | nothing saved; a label photo: "Can't read the label." (DR-34) |
  | `AI_NO_DEV_KEY` | simulator with no `CLAUDE_DEV_API_KEY` | add it to `Config/Local.xcconfig` |
- `-aiRecorded` (EZFeedDev only): recorded answers instead of Claude, no cost (`App/Dev/RecordedAI.swift`). With
  `-sampleData kitchen` it runs the first-day kitchen list (Design T7; `UITests/KitchenUITests`).
- Store and dev log (from step 2): `STORE_OPEN_FAILED`; EZFeedDev's 7-day log file (DX12).

## Toolchain

Xcode 27.2, the iOS 27.1 SDK or later, Swift 6.4, XcodeGen, gitleaks (`brew install xcodegen gitleaks`). CI runs on
GitHub's own Linux and `xcode-27` machines only: never a runner on the owner's Mac (public repository). The tests run
once for each push: on a pull request, and on `main`; a branch with no pull request runs only the commit guard (DX19).
Two machines share the app tests, and a failed tap test gets one second try; a warning on the run names it (DX20).

## Rule IDs in code (DX10)

Put the plan's rule ID in a comment where each rule is enforced (`// N3: salt limit 6 g`), and at the start of each
test's name (`n3_saltOverSixGramsIsBlocked`). Check each step: `grep -rn "<rule ID>" EZFeedCore App ShareExtension`.
