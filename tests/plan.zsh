#!/bin/zsh -f
emulate -LR zsh
setopt errexit nounset pipefail
cd "${0:A:h:h}"
base=$(<examples/mini.json)
integer count=0

check_plan() {
  local label=$1 input=$2 expected=$3 match=$4 json rc=0
  json=$(./farol simulate <<< "$input" 2>/dev/null) || rc=$?
  if (( rc != expected )); then
    print -u2 -- "FAIL $label (exit $rc, expected $expected)"
    return 1
  fi
  if (( expected == 65 )); then
    [[ -z "$json" ]]
  else
    [[ $(/usr/bin/plutil -extract source raw - <<< "$json") == simulation &&
       $(/usr/bin/plutil -extract canApply raw -expect bool - <<< "$json") == false &&
       $(/usr/bin/plutil -extract canRunJobs raw -expect bool - <<< "$json") == false &&
       "$json" == *"${match}"* ]]
  fi
  (( ++count ))
  print -- "ok $label"
}
check_plan baseline "$base" 0 baseline_lab_only
patch=${base/27.3/27.3.1}
check_plan patch "${patch/26C62/26C91}" 0 patch_candidate
check_plan mixed-build "$patch" 2 unknown_build_pair
check_plan wrong-model "${base/Mac16,10/Mac17,9}" 2 unlisted_model
older=${base/Mac16,10/Mac14,3}
check_plan older-mini "${older/M4/M2}" 0 test_after_power_failure
check_plan vault-off "${base/\"on\"/\"off\"}" 2 filevault_unconfirmed
check_plan vault-unknown "${base/\"on\"/\"unknown\"}" 2 filevault_unconfirmed
check_plan low-disk "${base/96/19}" 2 disk_reserve
check_plan disk-boundary "${base/96/20}" 0 rehearsal_only
check_plan little-memory "${base/: 16,/: 8,}" 2 below_pilot_memory
check_plan wrong-cpu "${base/: 1,/: 0,}" 2 requires_apple_silicon
check_plan missing '{}' 65 bad
check_plan malformed 'not an inventory' 65 bad
check_plan wrong-type "${base/96/\"96\"}" 65 bad
check_plan unsafe-string "${base/26C62/26C62;other}" 65 bad
rc=0
out=$(./farol apply 2>/dev/null) || rc=$?
[[ $rc == 64 && -z "$out" ]]
print -- "ok refuse-apply"
rc=0
live=$(./farol plan) || rc=$?
[[ $rc == 0 || $rc == 2 ]]
[[ $(/usr/bin/plutil -extract source raw - <<< "$live") == live &&
   $(/usr/bin/plutil -extract inventory.chip raw - <<< "$live") == "$(/usr/sbin/sysctl -n machdep.cpu.brand_string)" &&
   $(/usr/bin/plutil -extract inventory.build raw - <<< "$live") == "$(/usr/bin/sw_vers -buildVersion)" &&
   $(/usr/bin/plutil -extract inventory.model raw - <<< "$live") == "$(/usr/sbin/sysctl -n hw.model)" &&
   $(/usr/bin/plutil -extract canApply raw -expect bool - <<< "$live") == false &&
   $(/usr/bin/plutil -extract canRunJobs raw -expect bool - <<< "$live") == false ]]
print -- "ok live-local-inventory"
print -- "$(( count + 2 )) passed"
