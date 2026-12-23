#!/bin/bash
set -uo pipefail
out=pending-stop-out
mkdir -p "$out"
bad=0
note() { echo "RESULT $*"; }
build() { cargo test --locked -p ardia-app --test macos_harnesses --no-run --message-format=json-render-diagnostics > "$RUNNER_TEMP/built.json"; }
whole() { cargo test --locked -p ardia-app --test macos_harnesses -- webkit_native > "$out/$1.log" 2>&1; }
sw_vers
build || { note "BUILD failed"; exit 1; }
exe=$(python3 -I -c 'import json, sys
for line in open(sys.argv[1]):
    if line.startswith("{"):
        m = json.loads(line)
        if m.get("executable") and m.get("target", {}).get("name") == "macos_harnesses":
            print(m["executable"])' "$RUNNER_TEMP/built.json" | tail -1)
cp "$exe" "$out/pending-stop-harness" && strip -S -x "$out/pending-stop-harness" && codesign --force --sign - "$out/pending-stop-harness" || { note "PACKAGE failed"; exit 1; }
cp scripts/agent/pending-stop-package.sh "$out/run.sh"
note "package $(($(wc -c < "$out/pending-stop-harness") >> 20)) MB"
busy=()
for n in 1 2 3 4 5 6 7 8; do
  if [ "$n" = 5 ]; then for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do yes > /dev/null & busy+=($!); done; fi
  if whole "with-fix-$n"; then ended=passed; else ended=FAILED; bad=1; fi
  note "with the fix, round $n, busy processes ${#busy[@]}: $ended, $(grep -E '^[0-9]+ passed' "$out/with-fix-$n.log")"
  grep -E "^FAIL|after an early Stop|still loading|panicked" "$out/with-fix-$n.log"
done
kill "${busy[@]}" 2>/dev/null
grep -iE "early Stop|before the start|pending navigation stops" "$out/with-fix-1.log"
"$out/run.sh" --load --rounds 50 || note "run.sh ended with $?"
without() {
  local name=$1 file=$2 from=$3 to=$4 n
  cp "$file" "$RUNNER_TEMP/kept.rs"
  FROM=$from TO=$to python3 -I - "$file" <<'PY' || { note "MUTANT $name did not apply"; bad=1; return; }
import os, sys
path = sys.argv[1]
text = open(path).read()
assert text.count(os.environ["FROM"]) == 1, text.count(os.environ["FROM"])
open(path, "w").write(text.replace(os.environ["FROM"], os.environ["TO"]))
PY
  if build; then
    for n in 1 2; do
      if whole "without-$name-$n"; then note "without $name, round $n: NOTHING FAILED"; bad=1; else note "without $name, round $n: $(grep -E '^[0-9]+ passed' "$out/without-$name-$n.log")"; fi
      grep -E "^FAIL" "$out/without-$name-$n.log"
    done
  else
    note "MUTANT $name did not build"; bad=1
  fi
  cp "$RUNNER_TEMP/kept.rs" "$file"
}
without the-fix crates/ardia-webkit/src/page/macos/gate.rs "early_stop.borrow_mut().hold(start_pending)" "early_stop.borrow_mut().hold(start_pending) && false"
without cancelling crates/ardia-webkit/src/page/first_load.rs "        self.load = Some(load);
        self.held = false;" "        self.load = Some(load);"
exit "$bad"
