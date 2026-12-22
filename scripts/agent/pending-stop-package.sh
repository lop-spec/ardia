#!/bin/bash
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
load=0 rounds=100
while [ $# -gt 0 ]; do
  case "$1" in
    --load) load=1; shift ;;
    --rounds) rounds=$2; shift 2 ;;
    *) echo "usage: run.sh [--load] [--rounds N]" >&2; exit 64 ;;
  esac
done
out="$here/results-$(date +%H%M%S)"
mkdir -p "$out"
{ sw_vers; defaults read /System/Library/Frameworks/WebKit.framework/Resources/Info.plist CFBundleVersion; sysctl -n hw.ncpu; } | tee "$out/system.txt"
began=$(date "+%Y-%m-%d %H:%M:%S")
probe() {
  local log="$out/$1.log" pid waited=0
  (cd "$here" && exec env -i HOME="$HOME" PATH=/usr/bin:/bin TMPDIR="${TMPDIR:-/tmp}" USER="${USER:-}" ./pending-stop-harness webkit_native pending-stop-probe "$1" "$2") > "$log" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null && [ "$waited" -lt 1500 ]; do sleep 1; waited=$((waited + 1)); done
  if kill -0 "$pid" 2>/dev/null; then echo "$1: stopped after $waited s"; kill "$pid"; fi
  wait "$pid"
  echo "$1: exit $? after $waited s"
  grep -E "TALLY|panicked|PROBE (the|couldn)|still loading|never ended|ended late" "$log"
}
probe quiet "$rounds"
if [ "$load" = 1 ]; then
  busy=()
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do yes > /dev/null & busy+=($!); done
  trap 'kill "${busy[@]}" 2>/dev/null' EXIT
  probe loaded "$((rounds * 2))"
  kill "${busy[@]}" 2>/dev/null
fi
/usr/bin/log show --start "$began" --style compact --predicate 'process == "pending-stop-harness" AND subsystem == "com.apple.WebKit" AND (eventMessage CONTAINS "stopLoading:" OR eventMessage CONTAINS "Simulating a didFail" OR eventMessage CONTAINS "didStartProvisionalLoadForFrame:" OR eventMessage CONTAINS "didFailProvisionalLoadForFrame:" OR eventMessage CONTAINS "didReceiveServerRedirect" OR eventMessage CONTAINS "loadRequest:")' > "$out/webkit.log" 2>&1
wc -l "$out"/*
ls -d "$HOME"/Library/WebKit/pending-stop-harness "$HOME"/Library/Caches/pending-stop-harness "$HOME"/Library/HTTPStorages/pending-stop-harness* 2>/dev/null
exit 0
