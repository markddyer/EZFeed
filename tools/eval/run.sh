#!/bin/zsh
# ENG-T20, DX-T7: the recipe accuracy test. IT COSTS MONEY (Claude Sonnet and Haiku through the simulator's
# development key), so it runs only with the owner's yes, once, under a dollar cap (DX14).
#
#   1. The owner says yes and names a cap (default US$1). Then:  echo "cap 1.00" > Private/eval/yes
#   2. tools/eval/run.sh
#
# The yes file is used up before anything is sent: a second run stops and asks again. Each request is checked
# against the cap at its worst-case cost before it is sent (AppTests/RecipeEvalTests.swift, CappedTransport).
# Inputs: Private/eval/list.json and the saved pages it names (gitignored, E22). Result: Private/eval/results/.
# Re-run after any change to the paths in tools/eval/paths.txt (DX13): tools/eval/run.sh --changed shows them.
set -u
ROOT=${0:A:h:h:h}
EVAL=$ROOT/Private/eval
YES=$EVAL/yes
cd $ROOT

if [[ ${1:-} == --changed ]]; then
  LAST=$(grep -o 'Last baseline: `[0-9a-f]\{7,\}' docs/eval.md | tail -1 | tr -d '`' | cut -d' ' -f3)
  if [[ -z $LAST ]]; then echo "EVAL_NO_BASELINE: docs/eval.md names no baseline revision yet."; exit 1; fi
  echo "Changed since the last baseline ($LAST):"
  git diff --stat $LAST -- $(cat tools/eval/paths.txt)
  git status --short -- $(cat tools/eval/paths.txt)
  exit 0
fi

if [[ ! -f $EVAL/list.json ]]; then
  echo "EVAL_NO_INPUTS: Private/eval/list.json is missing. fix: see docs/eval.md, 'Inputs'."
  exit 1
fi
if [[ ! -f $YES ]]; then
  echo "EVAL_NEEDS_YES: this run costs money and has no yes. fix: ask the owner, then: echo \"cap 1.00\" > Private/eval/yes"
  exit 1
fi
CAP=$(awk '$1 == "cap" { print $2 }' $YES)
if ! [[ $CAP =~ '^[0-9]+(\.[0-9]+)?$' ]] || (( CAP <= 0 || CAP > 5 )); then
  echo "EVAL_BAD_YES: Private/eval/yes must say \"cap <dollars>\", above 0 and at most 5. It says: $(head -c 40 $YES)"
  exit 1
fi

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p $EVAL/used $EVAL/results
# Single use: the yes is moved away before any request can be sent.
mv $YES $EVAL/used/yes-$STAMP || { echo "EVAL_YES_NOT_USED: could not move the yes file; nothing sent."; exit 1; }

REVISION=$(git rev-parse --short HEAD)
if [[ -n $(git status --porcelain -- $(cat tools/eval/paths.txt)) ]]; then REVISION="$REVISION+changes"; fi
INPUTS=$(cd $EVAL && { cat list.json; python3 -I -c '
import json, sys
for item in json.load(open("list.json"))["recipes"]: print(item["file"])' | sort | xargs shasum -a 256; } \
  | shasum -a 256 | cut -c1-16)
OUT=$EVAL/results/$STAMP.json
LOG=$EVAL/results/$STAMP.log

echo "eval: revision $REVISION, inputs $INPUTS, cap US\$$CAP"
xcodegen generate >/dev/null
TEST_RUNNER_EZFEED_EVAL_DIR=$EVAL TEST_RUNNER_EZFEED_EVAL_CAP=$CAP TEST_RUNNER_EZFEED_EVAL_OUT=$OUT \
TEST_RUNNER_EZFEED_EVAL_REVISION=$REVISION TEST_RUNNER_EZFEED_EVAL_INPUTS=$INPUTS \
  xcodebuild test -project EZFeed.xcodeproj -scheme EZFeedDev \
  -destination "platform=iOS Simulator,name=${EZFEED_SIM:-iPhone 18 Pro}" -derivedDataPath build/dd \
  DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual \
  '-only-testing:EZFeedAppTests/RecipeEvalTests/eng_t20_recipeAccuracy()' >$LOG 2>&1
STATUS=$?
xcrun simctl shutdown all >/dev/null 2>&1

if [[ ! -f $OUT ]]; then
  echo "EVAL_NO_RESULT: the test wrote no result (exit $STATUS). Log: $LOG"
  grep -E "error:|EVAL_CAP|✘" $LOG | head -20
  exit 1
fi
python3 -I - $OUT <<'PY'
import json, sys
report = json.load(open(sys.argv[1]))
print(f"eval: spent about US${report['spent']:.3f} in {report['requests']} requests (cap US${report['cap']:.2f})")
if report.get("stopped"): print(report["stopped"])
def shown(c, places):
    # A value the app or the page does not give is left out of the JSON: show it as "-".
    app = c.get("app")
    app = "-" if app is None else round(app, places)
    mark = {None: "", True: " ok", False: " OUT"}[c.get("within")]
    # Owner's choice B (9 Dec 2026): a page figure its own list cannot give is shown, with why, but does not fail.
    if c.get("within") is False and c.get("pageDiffers"): mark = f" out, page differs ({c['pageDiffers']})"
    return f"{c['nutrient']} {app} vs {c.get('other', '-')}{mark}"
for r in report["results"]:
    lines = r.get("lines", [])
    missing = sum(1 for l in lines if not l.get("food") and not l.get("negligible"))
    page = ", ".join(shown(c, 1) for c in r.get("againstPage", []))
    hand = ", ".join(shown(c, 2) for c in r.get("againstHandWorked", []))
    print(f"- {r.get('name') or r['link']}: {r['outcome']}, {r.get('state', '')}, {len(lines)} lines "
          f"({missing} with no food), {len(r.get('fixes', []))} fixes; {page}" + (f"; hand-worked: {hand}" if hand else ""))
    for line in r.get("log", []):
        if " failed " in line or " waits " in line: print(f"    {line}")
print("figures: PASS" if report["figuresPass"] else "figures: FAIL")
print("Still by eye: every line and step against its page, and every fix real (the result file lists them).")
PY
echo "Result: $OUT"
