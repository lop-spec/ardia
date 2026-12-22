#!/bin/bash
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
load=0 rounds=100 busy_count=12 guard="" limit=97 silence=30 tidy=0
usage() {
  echo "usage: run.sh [--load] [--rounds N] [--busy N] [--guard 'READINGS COMMAND'] [--tidy]" >&2
  exit 64
}
while [ $# -gt 0 ]; do
  case "$1" in
    --load) load=1; shift ;;
    --tidy) tidy=1; shift ;;
    --rounds | --busy | --guard)
      [ $# -ge 2 ] && [ -n "$2" ] || usage
      case "$1" in
        --rounds) rounds=$2 ;;
        --busy) busy_count=$2 ;;
        --guard) guard=$2 ;;
      esac
      shift 2
      ;;
    *) usage ;;
  esac
done
case "$rounds$busy_count" in *[!0-9]*) usage ;; esac

out="$here/results-$(date +%H%M%S)-$$"
mkdir -p "$out" "$here/tmp"
busy=() sensor="" running="" stopped="" last_reading=0 lines_seen=0

say() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$out/summary.txt"; }

stop_load() {
  [ "${#busy[@]}" -gt 0 ] && kill "${busy[@]}" 2>/dev/null
  [ "${#busy[@]}" -gt 0 ] && wait "${busy[@]}" 2>/dev/null
  busy=()
}

stop_program() {
  [ -n "$running" ] || return 0
  kill "$running" 2>/dev/null
  for _ in 1 2 3 4 5; do kill -0 "$running" 2>/dev/null || return 0; sleep 1; done
  kill -9 "$running" 2>/dev/null
}

finish() {
  trap - EXIT INT TERM HUP
  stop_load
  stop_program
  [ -n "$sensor" ] && kill "$sensor" 2>/dev/null
  sync
}
trap finish EXIT
trap 'say "STOPPED by a signal"; exit 130' INT TERM HUP

start_load() {
  local owner=$$ n
  for ((n = 0; n < busy_count; n++)); do
    (
      trap - EXIT INT TERM HUP
      while kill -0 "$owner" 2>/dev/null; do for ((i = 0; i < 100000; i++)); do :; done; done
    ) &
    busy+=($!)
  done
}

too_risky() {
  [ -n "$guard" ] || return 1
  local total hottest
  total=$(($(wc -l < "$out/temps.log")))
  if [ "$total" -gt "$lines_seen" ]; then
    hottest=$(sed -n "$((lines_seen + 1)),${total}p" "$out/temps.log" |
      sed -nE 's/^.* chip max ([0-9]+) C.*$/\1/p' | sort -n | tail -1)
    lines_seen=$total
    if [ -n "$hottest" ]; then
      last_reading=$SECONDS
      if [ "$hottest" -ge "$limit" ]; then stopped="$hottest C, the limit is $limit C"; return 0; fi
    fi
  fi
  if [ $((SECONDS - last_reading)) -ge "$silence" ]; then
    stopped="no reading for $((SECONDS - last_reading)) s"
    return 0
  fi
  return 1
}

first_reading() {
  [ -n "$guard" ] || return 0
  : > "$out/temps.log"
  bash -c "exec $guard" >> "$out/temps.log" 2>&1 &
  sensor=$!
  last_reading=$SECONDS
  while ! grep -qE ' chip max [0-9]+ C' "$out/temps.log"; do
    if too_risky; then return 1; fi
    sleep 1
  done
  ! too_risky
}

probe() {
  local name=$1 kind=$2 count=$3 most=$4 guarded=$5 log="$out/$1.log" began waited=0 code
  began=$(date "+%Y-%m-%d %H:%M:%S")
  (cd "$here" && exec env -i HOME="$HOME" PATH=/usr/bin:/bin TMPDIR="$here/tmp" USER="${USER:-}" \
    ./pending-stop-harness webkit_native pending-stop-probe "$kind" "$count") > "$log" 2>&1 &
  running=$!
  while kill -0 "$running" 2>/dev/null; do
    if [ "$guarded" = 1 ] && too_risky; then
      stop_load
      stop_program
      break
    fi
    if [ "$waited" -ge "$most" ]; then
      say "$name: stopped, not done after $waited s"
      stop_program
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$running" 2>/dev/null
  code=$?
  running=""
  stop_load
  say "$name: exit $code after $waited s"
  grep -E "TALLY|panicked|PROBE (the|couldn)|still loading|never ended|ended late" "$log" | tee -a "$out/summary.txt"
  sync
  /usr/bin/log show --start "$began" --info --debug --style compact --predicate 'process == "pending-stop-harness"' 2>&1 | tail -n +2 > "$out/$name.system.log"
  grep -E "stopLoading|Simulating a didFail|didStartProvisionalLoad|didFailProvisionalLoad|didReceiveServerRedirect|loadRequest" "$out/$name.system.log" > "$out/$name.webkit.log"
  say "$name: $(($(wc -l < "$out/$name.webkit.log"))) WebKit loading messages out of $(($(wc -l < "$out/$name.system.log"))) in the system log"
  sync
}

in_parts() {
  local name=$1 left=$2 size=$3 guarded=$4 part=0 count
  while [ "$left" -gt 0 ]; do
    count=$((left < size ? left : size))
    left=$((left - count))
    part=$((part + 1))
    if [ "$guarded" = 1 ]; then
      if too_risky; then return 1; fi
      start_load
    fi
    probe "$name-$part" "$name" "$count" 600 "$guarded"
    [ -z "$stopped" ] || return 1
  done
}

{
  sw_vers
  defaults read /System/Library/Frameworks/WebKit.framework/Resources/Info.plist CFBundleVersion
  sysctl -n hw.ncpu
} | tee "$out/summary.txt"
in_parts calm "$rounds" 25 0
probe sweep quiet 0 1500 0
if [ "$load" = 1 ]; then
  if first_reading; then in_parts loaded "$((rounds * 2))" 40 1; fi
fi
if [ -n "$stopped" ]; then say "STOPPED for the Mac's sake: $stopped"; fi

for left in "$HOME/Library/WebKit/pending-stop-harness" "$HOME/Library/Caches/pending-stop-harness" \
  "$HOME/Library/HTTPStorages/pending-stop-harness" "$HOME/Library/HTTPStorages/pending-stop-harness.binarycookies"; do
  [ -e "$left" ] || continue
  if [ "$tidy" = 1 ]; then rm -rf "$left" && say "removed $left"; else say "left behind: $left"; fi
done
say "DONE, results in $out"
[ -z "$stopped" ] || exit 75
