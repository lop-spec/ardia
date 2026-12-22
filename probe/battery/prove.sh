#!/usr/bin/env bash
set -u
os=${1:?ubuntu or windows}; PYTHON=""
for name in python3 python; do "$name" -c 'import sys; sys.exit(sys.version_info < (3, 8))' 2>/dev/null && { PYTHON=$name; break; }; done
[ -n "$PYTHON" ] || { echo "no Python 3"; exit 3; }
P=crates/ardia-app/src/system_state L=crates/ardia-app/src/tab_lifecycle
mkdir -p target/proof; count=0 bad=0
tests() { cargo test --locked -p ardia-app --lib -- system_state tab_lifecycle telemetry_events counted::guard > out.log 2>&1; }
said() { awk '/panicked at/ {left=9} left>0 && !/^note:|^stack backtrace|^ +[0-9]+: |^$/ {print "    " $0} left>0 {left--}' out.log | head -60; }
keep() { count=$((count + 1)); cp out.log "target/proof/$1-$(printf %02d "$count").log"; }
mutate() { "$PYTHON" -I - "$@" <<'PY'
import sys
p,a,b=sys.argv[1:4]; s=open(p,encoding="utf8").read(); a=a.encode().decode("unicode_escape"); b=b.encode().decode("unicode_escape")
if s.count(a)!=1: sys.exit(f"{p} has {s.count(a)} of {a!r}")
open(p,"w",encoding="utf8",newline="\n").write(s.replace(a,b))
PY
}
whole() {
  echo "=== $1: clippy"; cargo clippy --locked --no-deps -p ardia-app --all-targets -- -D warnings > out.log 2>&1; local c=$?
  [ $c = 0 ] || { bad=1; grep -A14 -E "^(error|warning)" out.log | head -90; }; echo "exit $c (wanted 0)"
  echo "=== $1: tests"; tests; c=$?; grep -E "^test result|FAILED|^error" out.log | head -30; [ $c = 0 ] || { bad=1; said; grep -A14 "^error" out.log | head -60; }; keep "$1"; echo "exit $c (wanted 0)"
}
undo() {
  local part=$1 name=$2 test=$3; shift 3
  echo "=== $part, undone: $name"
  while [ $# -ge 3 ]; do mutate "$1" "$2" "$3" || { bad=1; echo "THE CODE ISN'T AS EXPECTED"; git checkout -q crates; [ "$part" = second ] || first; return; }; shift 3; done
  tests; local c=$?; grep -E "^test .*FAILED|^test result" out.log | sort -u | head -12; echo "--- messages"; said; keep "$part"
  if grep -q "could not compile" out.log; then bad=1; echo "DID NOT COMPILE"; grep -A12 "^error" out.log | head -40
  elif [ $c != 0 ] && grep -qE "^test .*$test \.\.\. FAILED" out.log; then echo "THE NAMED TEST FAILED: $test"
  else bad=1; echo "THE NAMED TEST DID NOT FAIL: $test"; fi
  git checkout -q crates; [ "$part" = second ] || first
}
first() { cp probe/battery/first/linux.rs $P/linux.rs; cp probe/battery/first/mod.rs $P/mod.rs; }

echo "##### FIRST PR: the battery off the main thread"; first; whole first
[ $bad = 0 ] || { echo "##### FIRST PR RESULT: failed before anything was undone"; }
if [ $bad = 0 ]; then
asks=asking_for_power_never_reads_on_the_callers_thread_and_ends_in_one_more_reading
undo first "whoever asks reads the battery" $asks \
  $P/mod.rs '        let counting = crate::counted::token();' '        self.read_power_while_asked();\n        let counting = crate::counted::token();'
undo first "a request during a reading is lost" $asks \
  $P/mod.rs '        self.power_asked.store(true, Ordering::SeqCst);\n        if self.power_being_read.swap(true, Ordering::SeqCst) {\n            return;\n        }' '        if self.power_being_read.swap(true, Ordering::SeqCst) {\n            return;\n        }\n        self.power_asked.store(true, Ordering::SeqCst);'
echo "=== first, undone: the Windows callback reads by itself"
mutate $P/windows.rs 'hub.ask_for_power();' 'hub.refresh_with(read);' || bad=1
node --test --test-name-pattern="only a worker asks the battery driver" scripts/gpui-invariants.test.mjs > out.log 2>&1; c=$?; keep first
if [ $c != 0 ] && grep -q "windows.rs: read) can wait for the battery driver" out.log; then echo "THE SOURCE CHECK FAILED, as wanted"; else bad=1; echo "THE SOURCE CHECK DID NOT FAIL"; tail -20 out.log; fi
git checkout -q crates; first
undo first "the first reading isn't taken over at once" a_power_reading_is_taken_over_at_once_and_only_later_changes_are_announced \
  $L/power_reading.rs 'coordinator.post(move |coordinator| coordinator.take_over_first_power(system));' 'let _ = (coordinator, AppCoordinator::take_over_first_power as fn(&AppCoordinator, SystemState));'
undo first "the first reading is announced when it is taken over" a_power_reading_is_taken_over_at_once_and_only_later_changes_are_announced \
  $L/power_reading.rs 'self.update_battery_saver(false, false);' 'self.update_battery_saver(true, false);'
undo first "the first reading is announced when it comes with a tick" a_first_reading_that_comes_with_a_tick_is_not_announced_either \
  $L.rs 'self.update_battery_saver(power_was_read, false);' 'let _ = power_was_read;\n        self.update_battery_saver(true, false);'
undo first "the state isn't read once after signing up" a_power_reading_that_came_before_anyone_listened_is_not_lost \
  $L/power_reading.rs 'let system = current_for_hub(Some(hub), forced);\n        self.bridge' 'let system = SystemState {\n            power_unread: true,\n            ..SystemState::default()\n        };\n        self.bridge'
undo first "a state sampled before the first reading undoes it" a_power_reading_is_taken_over_at_once_and_only_later_changes_are_announced \
  $L.rs 'Some(known) if system.power_unread => system.with_power_of(known),' 'Some(known) if system.power_unread && known.power_unread => system,'
undo first "unread counts as plugged in" recent_tabs_reload_by_memory_like_the_old_app \
  $L.rs 'let busy = system.power_unread\n        || system.on_battery' 'let busy = system.on_battery'
undo first "choosing the tabs to reload uses the last seen state" recent_tabs_reload_only_once_the_power_is_known_and_plugged_in \
  $L.rs '.system_now()\n            .map_or(0' '.bridge\n            .lock()\n            .lifecycle\n            .system\n            .map_or(0'
undo first "waking a chosen tab uses the last seen state" recent_tabs_reload_only_once_the_power_is_known_and_plugged_in \
  $L.rs 'let Some(system) = self.system_now() else {' 'let Some(system) = self.bridge.lock().lifecycle.system else {'
undo first "a freeze report says plugged in while unread" a_freeze_says_nothing_about_a_battery_nobody_has_read_yet \
  $P/mod.rs '(!self.power_unread).then_some(self.on_battery)' 'Some(self.on_battery)'
undo first "the reading thread doesn't carry the consent" every_continuation_in_ardia_app_counts_under_the_consent_it_began_under \
  $P/mod.rs 'crate::counted::thread_under("ardia-power-read", counting, move || {' 'std::thread::Builder::new().name("ardia-power-read".into()).spawn(move || {\n                let _ = counting;' \
  $P/mod.rs 'if let Err(problem) = spawned {' 'if let Err(problem) = spawned.map(|_| ()) {'
undo first "the watching thread doesn't carry the consent" every_continuation_in_ardia_app_counts_under_the_consent_it_began_under \
  $P/linux.rs 'crate::counted::thread_under("ardia-sys-state", crate::counted::token(), move || {' 'std::thread::Builder::new().name("ardia-sys-state".into()).spawn(move || {'
echo "##### FIRST PR RESULT: exit $bad"
fi
one=$bad; bad=0; git checkout -q crates
echo "##### SECOND PR: battery and memory pressure apart on Linux"; whole second
[ $bad = 0 ] || echo "##### SECOND PR RESULT: failed before anything was undone"
if [ $bad = 0 ]; then
apart=memory_pressure_still_arrives_while_the_battery_never_answers_or_has_no_reader
if [ "$os" != windows ]; then
undo second "one thread does both in turn" $apart \
  $P/linux.rs 'let _ = power_due.try_send(());' 'let _ = power_due;\n            hub.refresh_power(|| files.wait_for_power());' \
  $P/linux.rs '        power_due: &SyncSender<()>,\n    ) {' '        power_due: &SyncSender<()>,\n        files: &PowerFiles,\n    ) {' \
  $P/linux.rs '.run(hub, pressure, &power_due);' '.run(hub, pressure, &power_due, &files);'
undo second "without a battery thread nothing is watched" $apart \
  $P/linux.rs 'log::warn!("battery changes aren'"'"'t read: {problem}");' 'log::warn!("battery changes aren'"'"'t read: {problem}");\n        return false;'
else echo "(the Linux-only test and its two undone changes aren't built on Windows)"; fi
undo second "the battery thread doesn't carry the consent" every_continuation_in_ardia_app_counts_under_the_consent_it_began_under \
  $P/linux.rs 'crate::counted::thread_under("ardia-power", crate::counted::token(), move || {' 'std::thread::Builder::new().name("ardia-power".into()).spawn(move || {' \
  $P/linux.rs '            hub.refresh_power(|| files.wait_for_power());\n        }\n    })\n' '            hub.refresh_power(|| files.wait_for_power());\n        }\n    })\n    .map(|_| ())\n'
echo "##### SECOND PR RESULT: exit $bad"
fi
[ "$one" = 0 ] && [ "$bad" = 0 ]
