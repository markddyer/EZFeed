#!/bin/zsh
# Builds EZFeedDev for one fixed simulator, opens a screen with made-up data, and saves a
# screenshot (DX5; outside voice 7, DX review). Prints the PNG's path, or one fix line and exit 1.
#
#   tools/show-screen.sh today                       Today with the made-up day
#   tools/show-screen.sh plan -sampleData week       any other EZFeedDev launch flags follow
#   EZFEED_LOOK=dark tools/show-screen.sh styles     dark mode
#   EZFEED_TEXT=accessibility-extra-extra-extra-large tools/show-screen.sh styles
#   EZFEED_SIM="iPhone 18 Pro" tools/show-screen.sh today
#   EZFEED_DISPLAY=inner tools/show-screen.sh today   the Duo's inner screen (outer by default). Open the simulator
#                                                     first: no command opens its hinge, so a closed one gets a fix line
set -u

SCREEN=${1:-}
if [[ -z $SCREEN ]]; then
  echo "SHOW_SCREEN_USAGE: no screen given. fix: tools/show-screen.sh eat (or today, plan, shopping, recipes, me, styles, aiUse, recipe)"
  exit 1
fi
shift

ROOT=${0:A:h:h}
SIM_NAME=${EZFEED_SIM:-iPhone Duo}
LOOK=${EZFEED_LOOK:-light}
TEXT=${EZFEED_TEXT:-large}
BUNDLE=com.tracker.ezfeed.dev
OUT=$ROOT/build/screens/$SCREEN.png
LOG=$ROOT/build/screens/$SCREEN.log
mkdir -p $ROOT/build/screens
rm -f $OUT $LOG

# The fixed simulator, created if missing (the newest iOS runtime).
UDID=$(xcrun simctl list devices available -j | SIM_NAME=$SIM_NAME python3 -c '
import json, os, sys
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == os.environ["SIM_NAME"] and ".iOS-" in runtime:
            print(d["udid"]); sys.exit()')
if [[ -z $UDID ]]; then
  TYPE=$(xcrun simctl list devicetypes -j | SIM_NAME=$SIM_NAME python3 -c '
import json, os, sys
for t in json.load(sys.stdin)["devicetypes"]:
    if t["name"] == os.environ["SIM_NAME"]: print(t["identifier"]); break')
  if [[ -z $TYPE ]]; then
    echo "SHOW_SCREEN_NO_SIMULATOR: Xcode has no \"$SIM_NAME\". fix: install its runtime in Xcode > Settings > Components, or set EZFEED_SIM"
    exit 1
  fi
  UDID=$(xcrun simctl create "$SIM_NAME" "$TYPE")
fi
xcrun simctl bootstatus $UDID -b >/dev/null 2>&1
xcrun simctl ui $UDID appearance $LOOK
xcrun simctl ui $UDID content_size $TEXT

cd $ROOT
xcodegen generate --quiet
if ! xcodebuild build -project EZFeed.xcodeproj -scheme EZFeedDev -destination "platform=iOS Simulator,id=$UDID" \
     -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO -quiet >$LOG 2>&1; then
  echo "SHOW_SCREEN_BUILD_FAILED: EZFeedDev did not build. fix: read the first error in $LOG"
  exit 1
fi
xcrun simctl install $UDID build/dd/Build/Products/Debug-iphonesimulator/EZFeedDev.app
: >$LOG
xcrun simctl launch --terminate-running-process --stdout=$LOG --stderr=$LOG $UDID $BUNDLE \
  -openScreen $SCREEN "$@" >/dev/null

for _ in {1..120}; do
  if grep -q "SAMPLE_FLAG_BAD" $LOG; then
    grep -m1 "SAMPLE_FLAG_BAD" $LOG
    exit 1
  fi
  if grep -q "sample: $SCREEN ready" $LOG; then
    # The Duo has two screens; a phone with one screen lists none.
    DISPLAY_ARG=()
    WANT='LCD (primary)'
    [[ ${EZFEED_DISPLAY:-outer} == inner ]] && WANT='LCD-1'
    LINE=$(xcrun simctl io $UDID screenshot /dev/null 2>&1 | grep -F -- "--display=" | grep -F -- "$WANT" | head -1)
    [[ -n $LINE ]] && DISPLAY_ARG=(${${LINE#*--display=}%% *})
    [[ -n $LINE ]] && DISPLAY_ARG=(--display=$DISPLAY_ARG)
    # DX19: the inner screen of a closed Duo is dark, and the picture was black with no word about why.
    if [[ ${EZFEED_DISPLAY:-outer} == inner ]]; then
      if [[ -z $LINE ]]; then
        echo "SHOW_SCREEN_ONE_SCREEN: \"$SIM_NAME\" has no inner screen. fix: leave EZFEED_DISPLAY out, or set EZFEED_SIM=\"iPhone Duo\""
        exit 1
      fi
      WIDE=$(grep -m1 "sample: $SCREEN ready" $LOG | sed -nE 's/.*ready, ([0-9]+) wide.*/\1/p')
      if [[ -n $WIDE && $WIDE -lt 700 ]]; then
        echo "SHOW_SCREEN_CLOSED: the simulator is closed (the app is $WIDE points wide). fix: press Open under the phone in Xcode's Device Hub, then run this again"
        exit 1
      fi
    fi
    if ! xcrun simctl io $UDID screenshot $DISPLAY_ARG $OUT >>$LOG 2>&1 || [[ ! -s $OUT ]]; then
      echo "SHOW_SCREEN_NO_PICTURE: the screenshot failed. fix: read the last lines of $LOG"
      exit 1
    fi
    # DX19: the first launch after an install can still be opening when the line comes (the picture was the home
    # screen, 14 December 2026). So take pictures until two in a row are the same, 4 seconds at most.
    for _ in {1..8}; do
      sleep 0.5
      xcrun simctl io $UDID screenshot $DISPLAY_ARG $OUT.next >>$LOG 2>&1 || break
      if cmp -s $OUT $OUT.next; then break; fi
      mv $OUT.next $OUT
    done
    rm -f $OUT.next
    echo $OUT
    exit 0
  fi
  sleep 0.5
done
echo "SHOW_SCREEN_NOT_READY: no \"sample: $SCREEN ready\" line within 60 s. fix: read $LOG; check the screen name"
exit 1
