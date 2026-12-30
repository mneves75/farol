#!/bin/zsh -f
# No accounts, filesystem writes or launchd queries. Only the planners run here.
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

idle='{"mode":"system","ok":true,"active":0,"held":0,"queued":0,"drained":true}'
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

# Replace only the privileged observations. Never dispatch a change.
typeset -A fixture
read_receipt() { phase=$stage; journal=$stage; }
observe() { print -r -- "${fixture[$1]-absent}"; }
doctor() { check_health "$1" "$health"; }
SUDO_UID=1234
identity=lab
build=fixture
action=apply
stage=new
review
[[ ${#changes} == ${#resources} ]] || fail "empty machine"
expiry=$(( $(/bin/date +%s) + 300 ))
approval=$(token "$expiry")
check_token "$approval"
reject check_token "$(token $((expiry - 301)))"
fixture[db]=$expected[db]
reject review
stage=apply
review
reject check_token "$approval"
[[ $changes[1] == bin && ${#changes} == $(( ${#resources} - 1 )) ]] || fail "resume"
fixture=("${(@kv)expected}")
stage=complete
review
(( ${#changes} == 0 )) || fail "second apply"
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
stage=removed
for item in $changes; do fixture[$item]=absent; done
review
(( ${#changes} == 0 )) || fail "second undo"
fixture[cli]=$expected[cli]
reject review
print "Deployment preview, launchd definitions, approval, drift, resume and conditional undo passed (offline)."
