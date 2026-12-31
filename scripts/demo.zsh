#!/bin/zsh -f
# A single local job in a newly allocated private home. No installed services.
emulate -LR zsh
setopt errexit nounset pipefail
umask 077
cd "${0:A:h:h}"
if (( $+commands[agent-test-lock] )) && [[ ${1:-} != --under-lock ]]; then
  exec agent-test-lock --lane farol-demo -- /bin/zsh -f "${0:A}" --under-lock
fi
(( EUID != 0 )) || { print -u2 'Run as a standard user.'; exit 1; }
binary="${FAROL_BUILD_DIR:-$PWD/.build}/release/farold"
[[ -x $binary ]] || { print -u2 'Run swift build -c release first.'; exit 69; }
export FAROL_HOME
FAROL_HOME=$(/usr/bin/mktemp -d "$PWD/.fXXXXXX")
integer service=0
cleanup_farol_demo() {
  if (( service > 0 )); then
    kill -TERM "$service" 2>/dev/null || true
    wait "$service" 2>/dev/null || true
  fi
  /usr/bin/trash "$FAROL_HOME"
}
trap cleanup_farol_demo EXIT
trap 'exit 130' INT TERM
field() { /usr/bin/plutil -extract "$1" raw -; }
profile=examples/desired-state.json
plan=$("$binary" configure "$profile" | field planHash)
"$binary" apply "$profile" "$plan" >/dev/null
"$binary" serve &
service=$!
for i in {1..80}; do
  if [[ -S $FAROL_HOME/run/control.sock ]]; then break; fi
  kill -0 "$service" || exit 1
  /bin/sleep 0.1
done
epoch=$("$binary" capabilities | field epoch)
"$binary" submit "$epoch" morning-test canary
"$binary" worker --once
report=$("$binary" status morning-test)
print -r -- "$report"
[[ $(field state <<< "$report") == succeeded && $(field receipt.testCount <<< "$report") == 12 ]]
# Show only the exact PASS lines reconstructed and matched by the independent client.
proof=$(python3 -B client/farol.py --local "$binary" follow morning-test --origin rehearsal --epoch "$epoch") ||
  { print -ru2 -- "$proof"; exit 1; }
print -r -- "$proof"
python3 -B -c 'import json, sys
proof = json.load(sys.stdin)
if proof["verified"] is not True:
    sys.exit("Independent verification failed")
for name in proof["tests"]:
    print("PASS", name)' <<< "$proof"
print 'Demo finished. Its private database will go to Trash.'
