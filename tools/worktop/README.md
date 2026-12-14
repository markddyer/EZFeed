# The worktop's pictures

The page of every screen is a stone worktop with food on it (the plan: DR-41, DR-42). This folder makes its pictures.
AI makes each source picture from general words only; no picture is another person's photo (the repository is public).
The source pictures from Codex are large and are kept out of the repository, in `Private/worktop/`.

## The stone (DR-41)

- `grain.py` makes the three tiles of grain (`worktopGrain`, `worktopFlecks`, `worktopVeins`).
- `stone.swift` makes the stone's photograph for the light page and the dark page (`worktopStone`) from one picture of
  pale honed stone (`food/words/stone.txt` holds the words; the source is `Private/worktop/stone.png`).

After any change: run the look tests (`-only-testing:EZFeedAppTests/PlaceTests`). They read the pictures and check the
words on the page.

## The food (DR-42)

Each time of day (morning, midday, evening) has: one large picture for the screen's top right corner, one for the
bottom left corner, and eight small pictures of bits. Each has a dark-room version for the dark page.

1. **Ask Codex for the pictures.** The owner's rule: the picture maker in Codex, on his ChatGPT subscription; stop and
   tell him before a set that uses more than 10% of the week's limit (22 pictures in December 2026 used 1 point of the week).
   In an empty folder, with the words in `prompt.txt`:

   ```bash
   codex exec -s workspace-write -c 'model="gpt-6.2-sol"' -c 'model_reasoning_effort="low"' --skip-git-repo-check --ephemeral --json - < prompt.txt > run.jsonl
   ```

   The words are in `food/words/`: `morning.txt`, `evening.txt` (two large pictures and two pictures of bits each),
   `morning-large.txt` (the morning's large pictures again, with smaller fruit), `midday-large.txt`, `midday-bits.txt`.
   Sizes: 1774 x 887 (top right), 1254 x 1254 (bottom left), 1536 x 1024 (bits, four spills in each).
2. **One light.** Ask Codex to light each large picture again from a window at the top left
   (`food/words/window-light.txt`; add `-i lay-topright.png -i lay-bottomleft.png` to the command). It saves
   `lit-topright.png` and `lit-bottomleft.png`.
3. **The dark room.** Ask Codex for the dark-room version of each large picture in the same way
   (`food/words/dark-room.txt`). It saves `dark-topright.png` and `dark-bottomleft.png`. Never dim a whole picture in
   its place: the owner's rule is deeper shadows on the food, so that it belongs on the dark stone.
4. **Make the app's pictures:**

   ```bash
   tools/worktop/food/make.sh morning Private/worktop/morning
   ```

   It cuts each picture out, drops loose specks, adds a mild light of the same direction, makes the dark-room version
   of the bits, and writes "lay-<time>-top", "lay-<time>-corner" and "lay-<time>-crumbs-1" to "-8" into
   `App/Assets.xcassets`. A file that is not in the folder is left out.
5. **One scale.** Food is about 10 points for each centimetre. A picture is shown at 3x, at 0.75 of Codex's size. When
   Codex draws food too large or too small beside the rest, give that picture its own figure. The figures in use:
   morning `SCALE_CORNER=0.85`; evening `SCALE_TOP=0.62`; all others 0.75.
6. **Look at it on the stone**, in the app, light and dark, closed and open:

   ```bash
   ARGS=(-sampleData week -clock 2026-12-14T08:30); EZFEED_LOOK=dark tools/show-screen.sh today "${ARGS[@]}"
   ```

   Then run the look tests. `food/onstone.swift` lays one cut-out on a piece of stone, for a quick look before the app.

The midday bits were made in the trials, from two pictures of bits (`Private/worktop/midday/bits-source-a.png` and
`-b.png`); `make.sh midday` leaves them as they are and makes only their dark-room versions again.
