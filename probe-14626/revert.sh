#!/bin/bash
set -uo pipefail
f=third_party/gpui/gpui_macos/src/window.rs
run() { cargo test -q --locked -p gpui_platform --test attached_macos -- --display-link-close 2>&1 | grep -v "^warning\|^ *|\|^ *-->\|^$" | tail -12 | cut -c1-900; echo "$1 attached exit ${PIPESTATUS[0]}"; }
run "WITH FIX"
cargo test -q --locked -p gpui_macos --lib frame_liveness 2>&1 | tail -6
grep -n "present_mode.detached();" $f
perl -0pi -e 's/(lock\.frame_demand\.request\(\);\n)        lock\.present_mode\.detached\(\);\n/$1/' $f
git diff --stat -- $f
run "FIX REVERTED"
