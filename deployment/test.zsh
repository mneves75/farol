#!/bin/zsh -f
# No accounts, filesystem writes or launchd queries. Resource operations stay in memory.
emulate -LR zsh
setopt errexit nounset pipefail
source "${0:A:h}/farol-install.zsh"

reject() {
  if ( "$@" ) >/dev/null 2>&1; then fail "unexpected success: $1"; fi
}
field() { /usr/bin/plutil -extract "$1" raw "$file"; }

preview=$("$script" preview /bin/echo)
payload /bin/echo
[[ $preview == *"$(manifest)" ]] || fail "preview diverged from signed input"
[[ $preview == *"run /private/var/db/farol/run directory:farolcoord:wheel:755"* &&
   $preview == *"state /private/var/db/farol/state directory:farolcoord:wheel:700"* &&
   $preview == *"work /private/var/db/farol/work directory:farolworker:wheel:700"* ]] || fail "permissions"
reject "$script" preview "$kit"
reject "$script" preview /bin/echo extra
for feature in linuxGuest localModel 'linuxGuest|localModel'; do
  approved_profile "$(/usr/bin/sed -E '/"('"$feature"')":/s/"disabled"/"qualified"/' "$src[profile]" | sha)"
done
reject approved_profile "$(/usr/bin/sed '/"desktop":/s/"disabled"/"qualified"/' "$src[profile]" | sha)"
for role in coordinator worker; do
  file=$src[$role]
  if [[ $role == coordinator ]]; then account=farolcoord; verb=serve
  else account=farolworker; verb=worker; fi
  [[ $(field Label) == "local.farol.$role" && $(field UserName) == "$account" &&
     $(field ProgramArguments) == 3 && $(field ProgramArguments.0) == /usr/local/libexec/farol/farold &&
     $(field ProgramArguments.1) == --system && $(field ProgramArguments.2) == "$verb" &&
     $(field KeepAlive) == true && $(field Umask) == 63 ]] || fail "invalid job $role"
done

idle='{"mode":"system","ok":true,"active":0,"held":0,"queued":0,"drained":true,"reasons":["drained"]}'
check_health idle "$idle"
for counter in held queued active; do
  field_value="\"$counter\":0"
  reject check_health idle "${idle/$field_value/\"$counter\":1}"
  reject check_health idle "${idle/$field_value/\"$counter\":\"0\"}"
  reject check_health idle "${idle/$field_value,/}"
done
reject check_health idle '{"mode":"system","ok":true,"active":0,"held":0,"queued":0,"drained":false}'
check_health live '{"mode":"system","ok":true,"reasons":["qualification_required"]}'
reject check_health live '{"mode":"rehearsal","ok":true,"reasons":[]}'
reject check_health live '{"mode":"system","ok":true,"reasons":["worker_offline"]}'
reject check_health live '{"ok":false}'

# Replace every privileged read and write. Exercise the actual journal and plan code.
typeset -A fixture
read_receipt() {
  if [[ -n $entries ]]; then
    replay <<< "$entries"
    journal=$(sha <<< "$entries")
  fi
}
append_receipt() {
  if [[ -n $entries ]]; then entries+=$'\n'; fi
  entries+=$1
}
write_resource() {
  fixture[$1]=$3
  writes+=("$1")
}
approve_plan() {
  approved_plan=$fingerprint
  record "$action" "approved previous=$previous target=$target steps=${(j:,:)changes}"
}
typeset -a writes
observe() { print -r -- "${fixture[$1]-absent}"; }
doctor() { check_health "$1" "$health"; }
SUDO_UID=1234
release=$(manifest | sha)
identity=$(sha <<< lab)
build=fixture
action=apply
entries=''
health=$idle
review
[[ ${#changes} == ${#resources} && $report == "previous=none target=$release "* ]] || fail "empty machine"
expiry=$(( $(/bin/date +%s) + 300 ))
approval=$(token "$expiry")
check_token "$approval"
reject check_token "$(token $((expiry - 301)))"
entries="farol.receipt.v1 $identity"
if legacy=$( (review) 2>&1 ); then fail "accepted a v1 journal"; fi
[[ $legacy == *"original signed kit"* ]] || fail "missing legacy recovery guidance"
entries="farol.receipt.v2 $identity $identity"
reject review
entries=''
(
  execute_plan >/dev/null
  [[ "$writes" == "$resources" && $entries == "farol.receipt.v2 $identity $release"* ]] || fail "first execution"
  review
  before=$entries
  writes=()
  execute_plan >/dev/null
  [[ -z "$writes" && $entries == "$before" ]] || fail "no-op mutated state"
)
fixture[db]=$expected[db]
reject review
entries="farol.receipt.v2 $identity $release"
approve_plan
reject review  # Existing matching bytes without a recorded intent.
record apply "intent db"
review
reject check_token "$approval"
[[ $changes[1] == bin && ${#changes} == $(( ${#resources} - 1 )) &&
   $report == *"unconfirmed=db"*pending=bin,* ]] || fail "resume after write"
(
  execute_plan >/dev/null
  [[ $writes[1] == bin && ${#writes} == 11 ]] || fail "repeated completed write"
  review
  [[ $phase == complete && -z $pending ]] || fail "interrupted apply"
)
review_wrong_phase() { local action=undo; review; }
reject review_wrong_phase
record apply "verified db $expected[db]"
record apply "intent bin"
review
[[ $changes[1] == bin && $confirmed[db] == $expected[db] ]] || fail "resume before write"
fixture[db]=absent
reject review
fixture[db]=$expected[db]
for item in $changes; do
  if [[ $item == coordJob ]]; then
    # RunAtLoad may register a job after a reboot but before its recorded intent.
    (fixture[coordJob]=$expected[coordJob]; reject review)
  fi
  if [[ $item != bin ]]; then record apply "intent $item"; fi
  fixture[$item]=$expected[$item]
  record apply "verified $item $expected[$item]"
done
record complete verified
review
[[ ${#changes} == 0 && $previous == $release && $target == $release ]] || fail "second apply"
history_output=$(verb=history review)
[[ $history_output == *"apply verified db "*"complete verified"* ]] || fail "maintenance history"
reject replay <<< "$entries"$'\n'"removed truncated"
reject replay < <(print -rn -- "$entries")
for invalid in "intent db" "verified cli absent" "approved previous=none target=none steps=db"; do
  (record apply "$invalid"; reject review)
done
(
  fixture[workerJob]=absent
  review
  approve_plan
  fixture[coordJob]=absent
  reject review
)
(
  fixture[coordJob]=absent
  fixture[workerJob]=absent
  review
  approve_plan
  review
  record apply "intent coordJob"
  review
  [[ "$changes" == "coordJob workerJob" ]] || fail "resume two missing registrations"
  execute_plan >/dev/null
  [[ "$writes" == "coordJob workerJob" ]] || fail "repair wrote unrelated resources"
  review
  [[ $phase == complete && ${#changes} == 0 ]] || fail "repair unfinished"
)
fixture[profile]=modified
reject review
action=undo
health=$idle
reject review
fixture[profile]=$expected[profile]
review
[[ "$changes" == "workerJob coordJob worker coordinator cli probe profile" ]] || fail "undo order or retention"
health='{"mode":"system","ok":true,"drained":false,"active":0,"held":0,"queued":0}'
reject review
health=''
reject review
health=$idle
approve_plan
for item in $changes; do
  record undo "intent $item"
  fixture[$item]=absent
  if [[ $item == workerJob ]]; then
    (
      health=''
      history_output=$(action=apply verb=history review)
      [[ $history_output == *"undo intent workerJob"* ]] || fail "missing removal history"
      reject review
      health=$idle
      review
      execute_plan >/dev/null
      [[ $writes[1] == coordJob && $fixture[db] == $expected[db] ]] || fail "interrupted undo"
    )
  fi
  record undo "verified $item absent"
  if [[ $item == coordJob ]]; then
    review
    [[ $changes[1] == worker && $previous == $release && $target == none ]] || fail "resume undo"
    fixture[workerJob]=$expected[workerJob]
    reject review
    fixture[workerJob]=absent
  fi
done
record removed verified
review
(( ${#changes} == 0 )) || fail "second undo"
fixture[cli]=$expected[cli]
reject review
print "Deployment preview, launchd definitions, approval, drift, resume and conditional undo passed (offline)."
