#!/bin/zsh
# Checks a copy of the project before building (DX9; outside voice 1, DX review).
# Blocking gaps (exit 1) get one fix line each. The owner's own keys are notes only: the simulator
# builds and runs without them. Key values are never printed.
set -u
cd ${0:A:h:h}

gaps=0
gap() { echo "$1"; gaps=1 }

# Xcode 27.2 or later.
xcode=$(xcodebuild -version 2>/dev/null | awk 'NR==1 {print $2}')
if [[ -z $xcode ]]; then
  gap "DOCTOR_NO_XCODE: Xcode is not set up. fix: install Xcode 27.2, then sudo xcode-select -s /Applications/Xcode.app"
elif ! printf '27.2\n%s\n' $xcode | sort -V -C; then
  gap "DOCTOR_OLD_XCODE: Xcode $xcode is older than 27.2. fix: update Xcode"
fi

command -v xcodegen >/dev/null || gap "DOCTOR_NO_XCODEGEN: xcodegen is missing. fix: brew install xcodegen"
command -v gitleaks >/dev/null || gap "DOCTOR_NO_GITLEAKS: gitleaks is missing. fix: brew install gitleaks"

if [[ $(git config --get core.hooksPath) != .githooks ]]; then
  gap "DOCTOR_HOOKS_OFF: the commit guard is off in this copy. fix: git config core.hooksPath .githooks"
fi
[[ -x .githooks/pre-commit ]] || gap "DOCTOR_HOOK_NOT_RUNNABLE: .githooks/pre-commit cannot run. fix: chmod +x .githooks/pre-commit"

# The owner's keys: notes only.
notes=()
local_file=Config/Local.xcconfig
value() { awk -F= -v key=$1 '$1 ~ "^[[:space:]]*"key"[[:space:]]*$" {v=$2} END {gsub(/[[:space:]]/, "", v); print v}' $local_file }
if [[ ! -f $local_file ]]; then
  notes+="OWNER: no $local_file: needed for the phone and for AI, not the simulator. fix: cp Config/Local.xcconfig.example $local_file, then fill it in"
else
  team=$(value DEVELOPMENT_TEAM)
  [[ -z $team || $team == ABCDE12345 ]] && notes+="OWNER: no DEVELOPMENT_TEAM in $local_file: needed for the phone, not the simulator"
  client=$(value CLAUDE_CLIENT_ID)
  [[ $client != clid_* || $client == clid_your_client_id ]] && notes+="OWNER: no CLAUDE_CLIENT_ID in $local_file: needed for AI on the phone"
  devkey=$(value CLAUDE_DEV_API_KEY)
  [[ $devkey != sk-ant-* ]] && notes+="OWNER: no CLAUDE_DEV_API_KEY in $local_file: needed for AI in the simulator"
  unset team client devkey
fi

(( ${#notes} )) && printf '%s\n' "${notes[@]}"
if (( gaps )); then
  exit 1
fi
if (( ${#notes} )); then
  echo "doctor: ready for the simulator"
else
  echo "doctor: ready for the simulator and the phone"
fi
exit 0
