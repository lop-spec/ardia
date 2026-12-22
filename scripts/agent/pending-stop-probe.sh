#!/bin/bash
set -uo pipefail
out=pending-stop-out
mkdir -p "$out"
cargo fmt -p ardia-app -- --check || echo "FORMAT differs"
cargo test --locked -p ardia-app --test macos_harnesses --no-run --message-format=json-render-diagnostics > "$RUNNER_TEMP/built.json" || exit 1
exe=$(python3 -I -c 'import json, sys
for line in open(sys.argv[1]):
    if line.startswith("{"):
        m = json.loads(line)
        if m.get("executable") and m.get("target", {}).get("name") == "macos_harnesses":
            print(m["executable"])' "$RUNNER_TEMP/built.json" | tail -1)
[ -x "$exe" ] || { echo "no test program was built"; exit 1; }
cp "$exe" "$out/pending-stop-harness"
cp scripts/agent/pending-stop-package.sh "$out/run.sh"
strip -S -x "$out/pending-stop-harness"
codesign --force --sign - "$out/pending-stop-harness" || exit 1
otool -L "$out/pending-stop-harness" | tail -n +2 | grep -vE "^[[:space:]]+(/usr/lib/|/System/)" && echo "PACKAGE needs the libraries above from the build"
size=$(($(wc -c < "$out/pending-stop-harness") >> 20))
echo "PACKAGE $size MB before packing"
cargo test --locked -p ardia-app --test macos_harnesses -- webkit_native > "$out/whole.log" 2>&1
echo "WHOLE TEST exit $?"
grep -E "FAIL|passed, |still loading|never ended|ended late" "$out/whole.log"
"$out/run.sh" --load --rounds 100
sed -n 1,120p "$out"/results-*/quiet.log
if [ "$size" -ge 450 ]; then echo "PACKAGE too big to hand over, left on CI"; rm "$out/pending-stop-harness"; fi
exit 0
