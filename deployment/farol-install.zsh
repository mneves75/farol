#!/bin/zsh -f
# Fixed manifest. No destination, launchd label or command comes from the profile.
emulate -LR zsh
setopt errexit nounset pipefail
export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
readonly script=${0:A} kit=${0:A:h} db=/private/var/db/farol bin=/usr/local/libexec/farol
readonly receipt=/private/var/db/farol.install key=/private/etc/farol-release.pem
readonly -a resources=(db bin run state work profile probe cli coordinator worker coordJob workerJob)
typeset -A dest src owner mode expected observed
dest=(db $db bin $bin run $db/run state $db/state work $db/work profile $db/profile.json
      probe $bin/probe.zsh cli $bin/farold coordinator /Library/LaunchDaemons/local.farol.coordinator.plist
      worker /Library/LaunchDaemons/local.farol.worker.plist coordJob system/local.farol.coordinator workerJob system/local.farol.worker)
owner=(db root bin root run farolcoord state farolcoord work farolworker profile root probe root cli root
       coordinator root worker root coordJob farolcoord workerJob farolworker)
mode=(db 755 bin 755 run 755 state 700 work 700 profile 644 probe 755 cli 755 coordinator 644 worker 644)

fail() { print -ru2 -- "farol-install: $*"; exit 1; }
sha() { /usr/bin/shasum -a 256 "$@" | /usr/bin/awk '{print $1}'; }

# Byte-exact releases in order: default, Linux, model, both.
approved_profile() {
  case $1 in
    9c1e01ddfb962855a8792d8aabbf44fe60d085b0c63100e58fa349d3d372f41e|\
    5121ccf325e2ee906bde8643756ebaf797dca82b0c0c59a6a1117c81fe179347|\
    064042bfd1d3f4ef968c303db84917d491039f8b3b15e459a07e6037299d550c|\
    9a6f2add74a94c8131e0d3b0564c668ffb645cfab9b421ee3320801884c99772) return 0 ;;
    *) fail "unsupported profile" ;;
  esac
}

payload() {
  local item
  src=(profile "$kit/../examples/desired-state.json" probe "$kit/../probe.zsh" cli "$1"
       coordinator "$kit/local.farol.coordinator.plist" worker "$kit/local.farol.worker.plist")
  [[ -x $src[cli] && -x $src[probe] ]] || fail "expected executable CLI and probe"
  /usr/bin/plutil -lint -s "$src[coordinator]" "$src[worker]"
  for item in $resources; do
    if [[ $item == *Job ]]; then
      expected[$item]="running:$owner[$item]"
    elif [[ -n ${src[$item]-} ]]; then
      [[ -f $src[$item] && ! -L $src[$item] ]] || fail "invalid input $item"
      expected[$item]="file:root:wheel:$mode[$item]:$(sha "$src[$item]")"
      if [[ $item == profile ]]; then approved_profile "${expected[$item]##*:}"; fi
    else
      expected[$item]="directory:${owner[$item]}:wheel:$mode[$item]"
    fi
  done
}

manifest() {
  local item
  print -r -- "farol.deploy.v1 installer=$(sha "$script")"
  for item in $resources; do print -r -- "$item $dest[$item] $expected[$item]"; done
}

# Reject user-writable ancestors, links and extended ACLs before reading managed content.
plain() {
  local perm
  perm=$(/bin/ls -lde "$1" | /usr/bin/awk 'NR == 1 {print $1} END {if (NR != 1) exit 1}') || return 1
  [[ ! -L $1 && $perm != *+ && ${#perm} -ge 10 ]]
}
trusted() {
  local entry=$1
  while [[ $entry != / ]]; do
    plain "$entry" && [[ $(/usr/bin/stat -f '%u:%Lp' "$entry") == 0:[0-7][0145][0145] ]] ||
      fail "require root ownership without ACLs or group/other write: $entry"
    entry=${entry:h}
  done
}

authorize_release() {
  local entry name number groups volume
  local -a seen
  [[ $team =~ '^[A-Z0-9]{10}$' ]] || fail "expected Developer ID team"
  for entry in "$script" "$key" "$kit/release.sig" "${(@v)src}" "$bin:h" "$db:h" /Library/LaunchDaemons; do
    trusted "$entry"
  done
  manifest | /usr/bin/openssl dgst -sha256 -verify "$key" -signature "$kit/release.sig" >/dev/null ||
    fail "invalid release signature"
  /usr/bin/codesign --verify --strict --all-architectures \
    -R="anchor apple generic and certificate leaf[subject.OU] = \"$team\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$src[cli]"
  /usr/sbin/spctl --assess --type execute "$src[cli]"
  for name in farolcoord farolworker farolclient farolwatch; do
    number=$(/usr/bin/id -u "$name") || fail "missing account $name"
    groups=" $(/usr/bin/id -G "$name") "
    (( number >= 501 && ! ${seen[(Ie)$number]} && number != SUDO_UID )) &&
      [[ $groups != *' 80 '* && $groups != *' 0 '* ]] || fail "need distinct standard accounts: $name"
    seen+=("$number")
  done
  volume=$(/usr/sbin/diskutil info -plist /System/Volumes/Data | /usr/bin/plutil -extract VolumeUUID raw -)
  [[ -n $volume ]] || fail "cannot identify installation"
  identity=$(print -r -- "$volume $seen $(manifest | sha) $team $(sha "$key")" | sha)
}

job_state() {
  local item=$1 definition=worker verb=worker info pid rc process
  if [[ $item == coordJob ]]; then definition=coordinator; verb=serve; fi
  if info=$(/bin/launchctl print "$dest[$item]" 2>&1); then
    pid=$(print -r -- "$info" | /usr/bin/awk '$1 == "pid" && $2 == "=" && !found++ {print $3}')
    if [[ $pid == <-> && $info == *"path = $dest[$definition]"$'\n'* ]]; then
      process=$(/bin/ps -p "$pid" -o uid= -o command= | /usr/bin/awk '{$1=$1;print}') || process=''
      if [[ $process == "$(/usr/bin/id -u "$owner[$item]") $bin/farold --system $verb" ]]; then
        print -r -- "$expected[$item]"
        return
      fi
    fi
    print unknown
  else
    rc=$?
    (( rc == 113 )) || fail "cannot inspect $dest[$item]"
    print absent
  fi
}

observe() {
  local item=$1 entry=$dest[$1] meta
  if [[ $item == *Job ]]; then
    job_state "$item"
  elif [[ -L $entry ]]; then print conflict
  elif [[ ! -e $entry ]]; then print absent
  elif ! plain "$entry"; then print conflict
  elif [[ -d $entry ]]; then
    /usr/bin/stat -f 'directory:%Su:%Sg:%Lp' "$entry"
  elif [[ -f $entry && $(/usr/bin/stat -f '%u:%l' "$entry") == 0:1 ]]; then
    meta=$(/usr/bin/stat -f 'file:%Su:%Sg:%Lp' "$entry")
    print -r -- "$meta:$(sha "$entry")"
  else print conflict
  fi
}

decision() {
  local operation=$1 phase=$2 old=$3 desired=$4
  if [[ $old != absent && ( $phase == new || $old != $desired ) ]]; then print conflict
  elif [[ $operation == undo ]]; then
    if [[ $phase == new || ( $phase == removed && $old != absent && $desired != directory:* ) ]]; then print conflict
    elif [[ $old == absent || $desired == directory:* ]]; then print retain
    else print remove
    fi
  elif [[ $phase == undo || $phase == removed ]]; then print conflict
  elif [[ $old == $desired ]]; then print retain
  elif [[ $phase == complete && $desired != running:* ]]; then print conflict
  else print create
  fi
}

typeset -a changes
typeset identity phase report fingerprint journal
read_receipt() {
  phase=new
  journal=none
  if [[ -e $receipt || -L $receipt ]]; then
    plain "$receipt" && [[ -f $receipt && $(/usr/bin/stat -f '%u:%g:%Lp:%l' "$receipt") == 0:0:600:1 ]] ||
      fail "invalid receipt"
    [[ $(/usr/bin/head -n 1 "$receipt") == "farol.receipt.v1 $identity" ]] ||
      fail "receipt belongs to another release, installation or account set"
    phase=$(/usr/bin/tail -n 1 "$receipt" | /usr/bin/awk '{print $1}')
    [[ $phase == (apply|undo|complete|removed) ]] || fail "damaged receipt requires operator review"
    journal=$(sha "$receipt")
  fi
}

review() {
  local item next state
  changes=()
  report=""
  read_receipt
  for item in $resources; do
    state=$(observe "$item")
    observed[$item]=$state
    next=$(decision "$action" "$phase" "$state" "$expected[$item]")
    report+="$next $dest[$item] seen=$state expected=$expected[$item]"$'\n'
    if [[ $next == conflict ]]; then print -ru2 -- "$report"; fail "conflict, stopping without overwriting drift"; fi
    [[ $next != create && $next != remove ]] || changes+=("$item")
  done
  if [[ $action == undo ]]; then
    changes=("${(@Oa)changes}")
    if [[ $observed[coordJob] != absent ]]; then
      [[ $observed[cli] == $expected[cli] ]] || fail "no verified administrative client"
      require_idle
    elif [[ $observed[workerJob] != absent || ( $phase != removed && $phase != undo ) ]]; then
      fail "coordinator unavailable, cannot verify drain"
    elif [[ $phase == undo ]]; then
      /usr/bin/grep -q '^undo .* verified coordJob absent$' "$receipt" ||
        fail "coordinator unavailable without verified removal"
    fi
  fi
  fingerprint=$(print -r -- "$action $identity $SUDO_UID $build $journal $report" | sha)
}

doctor() {
  local response
  response=$("$bin/farold" --system doctor) || return 1
  check_health "$1" "$response"
}

require_idle() {
  doctor idle || fail "require responsive, drained coordinator with no active, held or queued jobs"
}

check_health() {
  local response=$2 reasons counter
  [[ $(/usr/bin/plutil -extract ok raw -expect bool - <<< "$response") == true &&
     $(/usr/bin/plutil -extract mode raw -expect string - <<< "$response") == system ]] || return 1
  if [[ $1 == idle ]]; then
    [[ $(/usr/bin/plutil -extract drained raw -expect bool - <<< "$response") == true ]] || return 1
    for counter in active held queued; do
      [[ $(/usr/bin/plutil -extract "$counter" raw -expect integer - <<< "$response") == 0 ]] || return 1
    done
  else
    reasons=$(/usr/bin/plutil -extract reasons json -expect array -o - - <<< "$response") || return 1
    [[ $reasons != *'"worker_offline"'* ]]
  fi
}

token() { print -r -- "$1.$(print -r -- "$1 $fingerprint" | sha)"; }
check_token() {
  local expires=${1%%.*} now=$(/bin/date +%s)
  [[ $expires =~ '^[1-9][0-9]{9}$' ]] && (( expires > now && expires <= now + 600 )) &&
    [[ $1 == "$(token "$expires")" ]] || fail "stale or mismatched approval, plan again"
}

record() {
  print -r -- "$1 $(/bin/date -u +%FT%TZ) $SUDO_UID $fingerprint $2" >> "$receipt"
}

change() {
  local item=$1 entry=$dest[$1] target=$expected[$1] definition=worker attempt
  [[ $(observe "$item") == "$observed[$item]" ]] || fail "changed during installation: $entry"
  record "$action" "intent $item"
  if [[ $action == undo ]]; then target=absent; fi
  if [[ $item == *Job ]]; then
    if [[ $action == undo ]]; then
      require_idle
      /bin/launchctl bootout "$entry"
    else
      if [[ $item == coordJob ]]; then definition=coordinator; fi
      /bin/launchctl bootstrap system "$dest[$definition]"
    fi
    for attempt in {1..40}; do
      if [[ $(observe "$item") == "$target" ]]; then break; fi
      /bin/sleep 1
    done
  elif [[ $action == undo ]]; then
    /bin/unlink "$entry"
  elif [[ $target == directory:* ]]; then
    /usr/bin/install -d -o "$owner[$item]" -g wheel -m "$mode[$item]" "$entry"
  else
    /usr/bin/install -o root -g wheel -m "$mode[$item]" "$src[$item]" "$entry"
  fi
  [[ $(observe "$item") == "$target" ]] || fail "verification failed: $entry"
  record "$action" "verified $item $target"
}

main() {
  local verb=${1:-help} action=apply team=${3:-} item attempt lockfd build
  case $verb in
    manifest|preview)
      (( $# == 2 )) || fail "expected path to farold"
      payload "$2"
      if [[ $verb == preview ]]; then
        print "OFFLINE PREVIEW only. No host inspection, signature check or installation."
        print "Create missing resources on first install. Keep data directories on undo."
      fi
      manifest
      return ;;
    plan|verify) (( $# == 3 )) || fail "expected CLI and team" ;;
    plan-undo) (( $# == 3 )) || fail "expected CLI and team"; action=undo ;;
    apply|undo) (( $# == 4 )) || fail "expected CLI, team and approval"; action=$verb ;;
    *) fail "usage: $script preview|manifest BIN  or  plan|apply|verify|plan-undo|undo BIN TEAM [APPROVAL]" ;;
  esac
  (( EUID == 0 )) && [[ ${SUDO_UID-} == <1-> ]] || fail "requires an authorized operator via sudo"
  [[ $2 == /* ]] || fail "absolute CLI path required"
  build=$(/usr/bin/sw_vers -buildVersion)
  payload "$2"
  authorize_release
  review
  print -r -- "$report"
  if [[ $verb == verify ]]; then
    [[ $phase == complete && ${#changes} == 0 ]] || fail "incomplete installation"
    doctor live || fail "coordinator not ready"
    print "verified (qualification still required)"
    return
  fi
  if [[ $verb == plan* ]]; then
    print -r -- "phase=$phase changes=${#changes} $action approval=$(token $(( $(/bin/date +%s) + 600 )))"
    return
  fi

  check_token "$4"
  zmodload zsh/system
  if [[ -e $receipt.lock || -L $receipt.lock ]]; then
    plain "$receipt.lock" && [[ -f $receipt.lock && $(/usr/bin/stat -f '%u:%g:%Lp:%l' "$receipt.lock") == 0:0:600:1 ]] ||
      fail "invalid installer lock"
  fi
  : >> "$receipt.lock"
  zsystem flock -t 0 -f lockfd "$receipt.lock" || fail "another installer is running"
  review
  check_token "$4"
  if [[ ${#changes} == 0 && $phase == (complete|removed) ]]; then
    if [[ $phase == complete ]]; then doctor live || fail "coordinator not ready"; fi
    print "no changes"
    return
  fi
  if [[ $phase == new ]]; then print -r -- "farol.receipt.v1 $identity" >> "$receipt"; fi
  record "$action" "approved $4"
  for item in $changes; do change "$item"; done
  review
  (( ${#changes} == 0 )) || fail "incomplete transition"
  if [[ $action == apply ]]; then
    for attempt in {1..30}; do
      if doctor live; then record complete verified; print "installed and responsive"; return; fi
      /bin/sleep 1
    done
    fail "coordinator not ready"
  fi
  record removed verified
  print "removed files and jobs, retained data and accounts"
}

if [[ $ZSH_EVAL_CONTEXT == toplevel ]]; then main "$@"; fi
