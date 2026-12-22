#!/bin/bash
set -uo pipefail
out=pending-stop-out
mkdir -p "$out"
sw_vers
defaults read /System/Library/Frameworks/WebKit.framework/Resources/Info.plist CFBundleVersion
sysctl -n hw.ncpu
cargo fmt -p ardia-app -- --check || echo "FORMAT differs"
cargo test --locked -p ardia-app --test macos_harnesses --no-run || exit 1
began=$(date "+%Y-%m-%d %H:%M:%S")
harness() { cargo test --locked -p ardia-app --test macos_harnesses -- webkit_native "$@"; }
status=0
harness 2>&1 | tee "$out/whole.log" | grep -E "FAIL|passed, |still loading" || status=1
harness pending-stop-probe quiet 100 > "$out/quiet.log" 2>&1 || status=1
grep -E "TALLY|panicked|PROBE (the|could)|still loading|never ended|ended late" "$out/quiet.log"
busy=()
for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do yes > /dev/null & busy+=($!); done
harness pending-stop-probe loaded 200 > "$out/loaded.log" 2>&1 || status=1
kill "${busy[@]}"
grep -E "TALLY|panicked|PROBE (the|could)|still loading|never ended|ended late" "$out/loaded.log"
log show --start "$began" --style compact --predicate 'subsystem == "com.apple.WebKit" AND (eventMessage CONTAINS "stopLoading:" OR eventMessage CONTAINS "Simulating a didFail" OR eventMessage CONTAINS "didStartProvisionalLoadForFrame:" OR eventMessage CONTAINS "didFailProvisionalLoadForFrame:" OR eventMessage CONTAINS "loadRequest:")' > "$out/webkit.log" 2>&1
wc -l "$out"/*
sed -n 1,120p "$out/quiet.log"
exit "$status"
