#!/bin/zsh -f
# Farol planning probe. No write, network, privilege escalation, or job submission.
emulate -LR zsh
setopt errexit nounset pipefail
export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin

invalid() {
  print -u2 -- 'Expected a complete inventory. See examples/mini.json.'
  exit 65
}

field() {
  /usr/bin/plutil -extract "$1" raw -expect "$2" - <<< "$snapshot" 2>/dev/null
}

(( $# == 1 )) || { print -u2 'Usage: ./farol plan | ./farol simulate < examples/mini.json'; exit 64; }
case $1 in
  plan)
    source_kind=live
    version=$(/usr/bin/sw_vers -productVersion) || invalid
    build=$(/usr/bin/sw_vers -buildVersion) || invalid
    model=$(/usr/sbin/sysctl -n hw.model) || invalid
    chip=$(/usr/sbin/sysctl -n machdep.cpu.brand_string) || invalid
    arm=$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null) || arm=0
    bytes=$(/usr/sbin/sysctl -n hw.memsize) || invalid
    [[ "$bytes" =~ '^[1-9][0-9]{1,15}$' ]] || invalid
    ram=$((bytes / 1073741824))
    free=$(/bin/df -Pk /System/Volumes/Data | /usr/bin/awk 'NR == 2 && $4 ~ /^[0-9]+$/ { print int($4/1048576) }') || invalid
    fv=unknown
    if line=$(/usr/bin/fdesetup status 2>/dev/null); then
      case "$line" in
        'FileVault is On.') fv=on ;;
        'FileVault is Off.') fv=off ;;
      esac
    fi
    ;;
  simulate)
    source_kind=simulation
    snapshot=$(/bin/cat)
    version=$(field version string) || invalid
    build=$(field build string) || invalid
    model=$(field model string) || invalid
    chip=$(field chip string) || invalid
    arm=$(field arm64 integer) || invalid
    ram=$(field ramGiB integer) || invalid
    free=$(field freeGiB integer) || invalid
    fv=$(field fileVault string) || invalid
    ;;
  *) print -u2 -- 'Only plan and simulate are available.'; exit 64 ;;
esac

# Restrict inventory fields before interpolating them in JSON.
[[ "$version" =~ '^[0-9]{1,3}\.[0-9]{1,3}(\.[0-9]{1,3})?$' &&
   "$chip" =~ '^[[:alnum:] .()@_-]{1,80}$' &&
   "$build" =~ '^[[:alnum:]]{1,24}$' && "$model" =~ '^[[:alnum:]]{1,32},[0-9]{1,4}$' &&
   "$ram" =~ '^[1-9][0-9]{0,4}$' && "$free" =~ '^(0|[1-9][0-9]{0,8})$' &&
   "$arm" == [01] && "$fv" == (on|off|unknown) ]] || invalid

typeset -a blockers
power=verify_manually
case $model in
  Mac16,10|Mac16,11|Mac17,16|Mac18,5) power=test_always_on_power_connection ;;
  Macmini9,1|Mac14,3|Mac14,12) power=test_after_power_failure ;;
  *) blockers+=(unlisted_model) ;;
esac
(( arm )) || blockers+=(requires_apple_silicon)
case "$version/$build" in
  27.3/26C62) track=baseline_lab_only ;;
  27.3.1/26C91) track=patch_candidate ;;
  *) track=unqualified; blockers+=(unknown_build_pair) ;;
esac
[[ $fv == on ]] || blockers+=(filevault_unconfirmed)
(( free >= 20 )) || blockers+=(disk_reserve)
(( ram >= 16 )) || blockers+=(below_pilot_memory)
result=rehearsal_only
exit_code=0
if (( ${#blockers} )); then
  result=blocked
  exit_code=2
fi
reasons=()
for reason in "${blockers[@]}"; do reasons+=("\"$reason\""); done
cat <<JSON
{
  "schema": 1,
  "probeVersion": "0.1.0",
  "generatedAt": "$(/bin/date -u +%Y-%m-%dT%H:%M:%SZ)",
  "enrolledNode": null,
  "source": "$source_kind",
  "inventory": {"version":"$version","build":"$build","model":"$model","chip":"$chip","arm64":$arm,"ramGiB":$ram,"freeGiB":$free,"fileVault":"$fv"},
  "track": "$track",
  "result": "$result",
  "blockers": [${(j:,:)reasons}],
  "proposed": {"maxHeavy":1,"reserveGiB":20,"powerCheck":"$power","desktop":false,"inference":false},
  "stillRequired": ["verify_current_security_updates","verify_private_reachability","reboot_and_unlock","complete_logged_out_job","recover_after_ups_shutdown","restore_on_clean_host"],
  "canApply": false,
  "canRunJobs": false
}
JSON
exit $exit_code
