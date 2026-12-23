#!/bin/bash
set -uo pipefail
f=crates/ardia-webkit/src/page/first_load.rs
bad=0
note() { echo "RESULT $*"; }
( cargo install --locked --version 0.68.0 kani-verifier --target-dir "$RUNNER_TEMP/kani-build" && cargo kani setup ) > "$RUNNER_TEMP/kani-install.log" 2>&1 &
kani=$!
if cargo fmt -p ardia-webkit -p ardia-app -- --check; then note "format ok"; else note "FORMAT differs"; bad=1; fi
if cargo clippy --locked -p ardia-webkit --all-targets -- -D warnings; then note "clippy ok"; else note "CLIPPY failed"; bad=1; fi
tests() { cargo test --locked -p ardia-webkit --lib first_load 2>&1; }
if tests | tee "$RUNNER_TEMP/tests.log" | grep -E "^test result|FAILED|panicked|^error"; then :; fi
grep -q "^test result: ok" "$RUNNER_TEMP/tests.log" && note "tests ok" || { note "TESTS failed"; tail -60 "$RUNNER_TEMP/tests.log"; bad=1; }
without() {
  local name=$1 from=$2 to=$3
  FROM=$from TO=$to python3 -I - "$f" <<'PY' || { note "MUTANT $name did not apply"; bad=1; return; }
import os, sys
path = sys.argv[1]
text = open(path).read()
assert text.count(os.environ["FROM"]) == 1, text.count(os.environ["FROM"])
open(path, "w").write(text.replace(os.environ["FROM"], os.environ["TO"]))
PY
  tests > "$RUNNER_TEMP/mutant.log"
  if grep -q "^test result: FAILED" "$RUNNER_TEMP/mutant.log"; then
    note "without $name: $(sed -nE 's/^test .*::([a-z_]+) \.\.\. FAILED$/\1/p' "$RUNNER_TEMP/mutant.log" | tr '\n' ' ')"
  else
    note "without $name: NOTHING FAILED"; grep -E "^error" -A6 "$RUNNER_TEMP/mutant.log" | head -20; bad=1
  fi
  git checkout -q -- "$f"
}
without "holding the Stop" "self.held = self.load.is_some();" "self.held = false;"
without "a newer load cancelling it" "        self.load = Some(load);
        self.held = false;" "        self.load = Some(load);"
without "a load of the page cancelling it" "if !awaited && !by_page {" "if !awaited {"
without "leaving it alone when an older load starts late" "if !awaited && !by_page {" "if !awaited && !by_page && self.load.is_none() {"
without "comparing the load" "Some(Unstarted::Sent(navigation)) => ours(navigation)," "Some(Unstarted::Sent(navigation)) => { ours(navigation); true }"
without "ending the wait at the start" "        self.load = None;
        awaited && self.held" "        awaited && self.held"
without "checking that the start is still pending" "if !start_pending {" "if !start_pending && self.load.is_none() {"
without "restored tabs" "Some(Unstarted::Restored) => true," "Some(Unstarted::Restored) => false,"
if wait "$kani"; then note "kani installed"; else note "KANI didn't install"; tail -20 "$RUNNER_TEMP/kani-install.log"; bad=1; fi
kani_run() { cargo kani -p ardia-webkit --harness an_early_stop_reaches_only_the_newest_unstarted_load_and_only_once --exact 2>&1 || cargo kani -p ardia-webkit --harness an_early_stop_reaches_only_the_newest_unstarted_load_and_only_once 2>&1; }
kani_run > "$RUNNER_TEMP/kani.log"
if grep -q "VERIFICATION:- SUCCESSFUL" "$RUNNER_TEMP/kani.log"; then note "kani ok: $(grep -E 'Verification Time|Complete -' "$RUNNER_TEMP/kani.log" | tail -2 | tr '\n' ' ')"; else note "KANI failed"; tail -40 "$RUNNER_TEMP/kani.log"; bad=1; fi
exit "$bad"
