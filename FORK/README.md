# Ardia Windows fork (`lop-spec/ardia`, branch `fork/windows-stability`)

This fork starts from upstream commit `9a5a272a17b75eca1960d3644d7af64b27d15489` and changes the Windows build only at platform boundaries. Other platforms keep the upstream behavior and tests. Nothing here changes the upstream license, notices or third-party attributions.

Status legend: **done** = implemented and locally verified; **blocked** = not finished, with the reason and unblock condition written down; **not measured** = no verified sample, so no number is claimed.

## 1. Changes in the Windows fork

### M2 — caption buttons at the top-right corner (done, local tests)

- `crates/ardia-ui/src/window/caption_buttons.rs`: on Windows, non-bare spots keep only the app menu on the left; the corner always holds Minimize, Maximize/Restore and Close in system order (Close at the far right). Full-screen still draws no buttons. `wants_corner`, `controls_on_screen`, `strip_peek_controls`, `corner_plate` and the caption drawing derive from the same placement.
- `crates/ardia-ui/src/window/layout.rs`: the Windows caption anchor stays `[width - inset, inset + row.center]` when a side panel, dock rail or the right sidebar opens; the sidebar header yields room once the sidebar is fully docked (`crates/ardia-ui/src/sidebar/header_room.rs::corner_over_peek`).
- `crates/ardia-ui/src/little_ardia/` and `crates/ardia-ui/src/settings/mod.rs`: the Small Ardia window and Settings draw their captions right-anchored on Windows and reserve the trailing room.
- Evidence: `cargo test --locked -p ardia-ui --lib -- caption_buttons window_buttons window_frame_drag corner_plate_overlays extension_corners extension_popup` → 132 passed, 0 failed (log in the local handoff folder; not committed).
- Runtime evidence (hidden Anode seat, session 2, fresh data dir, ci-package build of candidate `6d37df2`): `scripts/windows/fork-check.ps1 -Candidate <app> -Case captions` → PASS. On a 1280×680 client the UIA tree reports Menu at x=10..26, Minimize 1211..1227, Maximize 1229..1245, Close 1247..1263; `close.right` equals client right (1280) − 9 − 8 = 1263 with delta 0 px, so the buttons sit at the top-right corner in system order with the menu on the left. `-Case smoke` → PASS (window opened, process alive). Raw samples stay in the local handoff folder (not committed).
- M2 acceptance matrix (what is actually checked, not a claim for unrun cases):

| Scenario | Unit evidence | Runtime evidence |
| --- | --- | --- |
| 100% scale, 1280×680, one sidebar layout | Windows placement and edge tests pass | PASS (UIA, delta 0 px) |
| 125/150/200% scale | Placement math is in logical units scaled once by `px`; no separate scale row | not run (fork-check has no scale option) |
| narrow window / maximized | `a_side_panel_wider_than_a_narrow_window_keeps_the_caption_buttons_on_screen`, placement tests cover maximized | maximized resize not run |
| left/right sidebar, floating/docked, sidebar drag | `the_caption_buttons_draw_in_one_place_at_a_time`, `corner_buttons_over_a_right_sidebar_claim_header_room`, sliding-sidebar and dock-rail tests | dock width drag not run |
| horizontal strip and peek | `a_peeking_horizontal_strip_makes_room_for_the_window_controls`, strip-peek placement tests | not run |
| side panel, replacement toolbars, overlays | `an_open_side_panel_leaves_the_windows_caption_corner_at_the_window_edge`, replacement-toolbar and overlay-clearance tests | not run |
| full screen in/out | `windows_draws_the_menu_and_caption_buttons_where_the_mac_has_traffic_lights` (no caption buttons in full screen) | not run |
| Settings / Little Ardia | right-anchored caption helpers and reserved trailing room covered by existing tests | not run |
| mouse hit (`HTMAXBUTTON`/`HTCAPTION`), drag exclusion, close confirm | native hit-test code in `gpui_windows/src/events.rs` is unchanged; `pressing_a_caption_button_never_starts_a_window_drag` passes | hit-test matrix not run in the seat |
| A0 baseline contrast | no baseline build in this pass | not run; X builds A0 and re-runs `-Case repro,captions` |

- The remaining runtime rows are unverified, not silently passed: they need a seat that can change DPI and window size and inject native clicks; no baseline A0 app exists locally.

### M3 — extension popup showing a solid colour (design B implemented, CI build verified; pixel check pending)

- Design B adds one explicit hosting role for extension popups: `gpui::NativeViewRole::{Embedded, HostedPopup}` in `third_party/gpui/gpui/src/window/native_view.rs`, a `PlatformWindow::attach_native_view_with_role` / `try_adopt_staged_native_view_with_role` pair in `platform.rs` (defaults delegate to the existing attach, so macOS, Linux and the test platform behave as before), and `crates/ardia-ui/src/window/native_views.rs::attach_as` (page views still call `attach` with `Embedded`; `crates/ardia-ui/src/popovers/extensions.rs::popup_body` calls `attach_as(..., HostedPopup)`).
- On Windows (`third_party/gpui/gpui_windows/src/native_views.rs`) a `HostedPopup` keeps the engine-owned top-level window: GPUI never creates a child container and never calls `SetParent`; it sets the popup's owner to the GPUI window (`GWLP_HWNDPARENT`), adds `WS_EX_NOACTIVATE` so clicks do not steal activation, hides it until a painted scene with opacity > 0 gives it a placement, positions it in screen pixels from the GPUI client origin (`GetDpiForWindow` scale for the rounded `SetWindowRgn` clip), follows `WM_MOVE` / `WM_SIZE` / `WM_DPICHANGED` / `WM_ACTIVATE` through `NativeViews::follow_host` (no per-frame polling; `SIZE_MINIMIZED` hides hosted popups), and on release hides it and restores its original owner, style and ex-style without destroying or reparenting the engine window. Stale windows are detected by comparing `GW_OWNER` with the GPUI window before any restore or placement. GPUI input routing (`view_containing`, `has_mouse_capture`) stays embedded-only, while focus handoff (`focus_in_any_view`) covers both roles. The existing `popup_focus` anti-focus-steal logic is unchanged.
- Unit test `a_native_view_keeps_the_role_it_was_attached_with` in `native_view.rs` covers both roles on the test platform. Compile and tests run in GitHub Actions on PR #1 (the local machine's sccache wrapper cannot compile this crate graph; no local numbers are claimed).
- Pixel verification (real identity-authenticator empty profile + self-built test extension, 100-cycle pixel histograms, fail-on-revert, focus/residue/pass-through) is not done yet: the hidden seat's Chromium GPU process fails at launch, and a final build of this commit is still needed. Unblock: build on CI, then run the 06 §5 pixel check on a desktop where the engine renders.

### M4 — background automation extension without the debug infobar (artifacts ready, probe blocked)

- Artifacts in `docs/automation-extension/`: fork-repacked Playwright background extension `pi-background.crx` (CRX3, RSA-2048, signature verified against `public-key.b64.txt`), extension ID `jjhakbmjfbigcfkflhlcocofcchnfefl`, version `0.4.0.8`, update feed `update.xml` served from `https://raw.githubusercontent.com/lop-spec/ardia/fork/windows-stability/docs/automation-extension/update.xml`, and `id.txt`. The private key stays on the maintainer machine in a private folder and is not committed. The manifest `key` is stripped; Playwright `LICENSE` is kept; the pairing file is not packed; the `extensionId` inside the CRX copy points to the fork ID.
- Scripts: `scripts/windows/automation-policy-install.ps1` (writes only `HKCU\Software\Policies\Helium\ExtensionSettings\<id>` with `{"installation_mode":"normal_installed","update_url":"..."}`, backs up the key with `reg export`, backs up and rewrites `extensionId` in the two `pi-background-config.mjs` copies, writes `restore-manifest.json`) and `scripts/windows/automation-policy-uninstall.ps1` (removes only that value, removes keys it created, restores both Pi configs and verifies). `normal_installed` is preferred so the user keeps the UI switch; `force_installed` is the fallback. Both scripts accept `-DryRun`, which skips every registry read and write; `scripts/windows/automation-policy.test.ps1` passes (both configs backed up and rewritten, reuse of the backup refused, both configs restored, missing manifest refused) and the registry key stayed absent.
- **Probe not executed.** `HKCU\Software\Policies\Helium` is per-user and the owner's daily Ardia (`session 4`) was running during this pass; writing the policy would have reached that live browser, which the task forbids. The 20/20 Pi task, stop-in-1s and focus checks also need the real pairing and identity extension, which were not touched. Unblock: run on a machine or window where no daily Ardia/Helium is running, install with backup, then verify extension location, no infobar, 20/20 task, stop ≤1 s and no focus steal, then uninstall and confirm no residue.
- Not used: no engine patch, no global debugger switch, no UI auto-dismiss, no policy keys outside the extension value.

### M5 — first-batch removals on Windows

Implemented with the R0 rules: `Availability::WindowsForkRemoved` in `crates/ardia-state/src/commands/availability.rs` (refusal on Windows only), `- "removed-in-windows-fork"` as a Windows-only `not-applicable` reason in `scripts/parity-check.mjs` and its test, and `When::ForkRemoved` for settings rows.

| Item | What changed on Windows | Status |
| --- | --- | --- |
| R1 Program control / CLI / remote control | Windows refuses program control unless the data dir is a scratch test profile and the engine reports `testInstance` (`program_control.rs`); the control server, remote host, tab reporting and restore/ask hooks are gated too. `cliControl`, `cliPrivateWindows`, `cliRemoteControl` and `showCliPill` rows are hidden and their matrix entries are `not-applicable:removed-in-windows-fork`; CLI tests/single-instance handoff remain. | done in this pass |
| R2 Sync | Sync settings rows, the Automations/Plugins panes and sync-related destinations are hidden on Windows; `ui_host`, profile sync writes, `sync_engine/ui_bridge` and `control_ops` refuse sync work early, while local data is never deleted. `cloud-sync` is `not-applicable:removed-in-windows-fork`, and `features.status` reports `syncCapability: "disabled-in-windows-fork"`. | done in this pass |
| R3 Automations, Air Traffic, Live Folders, Calendar | Automations pane/rows and commands are hidden; automation rule dirs, live-folder GitHub checks, Air Traffic routing/imports, menu entries and boot prewarm/start paths stop on Windows; report hub starts alone. `air-traffic-control` and `liveFolderIcon` are `not-applicable:removed-in-windows-fork`. | done in this pass |
| R6 Plugins v3 | Plugins pane and settings rows are hidden, Manage Plugins/Plugin Inspector commands are `WindowsForkRemoved`, boot preload/start_plugins/install UI and update stop hooks return early on Windows. `plugin-host-contract`, `managePlugins` and `pluginInspector` are `not-applicable:removed-in-windows-fork`. | done in this pass |
| R8 Containers UI | Settings rows `profiles.containers` and `profiles.containerIndicator` hidden; container sheet commands ignored; tab menu container entries empty; `containerIndicator` matrix row set to `not-applicable:removed-in-windows-fork`. Old container settings, isolation data and engine refusals are kept. Verified: `cargo test --locked -p ardia-ui --lib -- settings_containers container_menus` → 10 passed, 0 failed; `cargo check --locked -p ardia-app-host` ok; `node scripts/parity-check.mjs` ok. | done in this pass |
| R10 Memory Saver UI | `advanced.memorySaver` and `advanced.sleepUnusedTabsAfter` rows are hidden on Windows (the sleep row's `When::MemorySaver` is unavailable there); `advanced.keepActiveSites` stays available because it also serves busy tab warnings, and its reveal target points to `advanced.busyTabWarnings` on Windows (`settings/reveal_targets.rs`). Old settings (`memorySaver`, `memorySaverMode`, `sleepUnusedTabsAfter`, `loadProfilesWhenOpened`, `unloadProfilesAfter`) and the memory-pressure policy stay untouched. Matrix: those five keys set to `not-applicable:removed-in-windows-fork` under `settings`. | done in this pass |
| R11 Check-in and share ask | `crates/ardia-ui/src/ntp/extras.rs` never builds the check-in card or the telemetry share ask on Windows (before animation and counting, so `ask_shown`/moved-card counts stay zero); `crates/ardia-app/src/ntp_extras.rs::change` ignores every change except `ReleaseNotesRetired` on Windows, so no fake read or consent is written; stored sharing state is untouched. No feature-matrix entry exists for these cards. | done in this pass |
| R12 Release notes after update | `crates/ardia-app/src/app_commands.rs`: automatic release-notes opening after a version change is disabled on Windows (the version marker is still saved in the background); explicit `force_release_notes` launches and manual `open_release_notes` still work. The `releaseNotes` matrix row stays `implemented` because manual viewing remains. | done in this pass |
| R9 Reader | Windows fork drops every Reader entry: `ToggleReader` is `WindowsForkRemoved` (palette, shortcuts list and control socket refuse it), the toolbar reader button and its hover slot never appear, the pane/tab-sheet menu skips it, the site-controls menu returns no reader entries, and `window/commands.rs` does not send `HostCommand::ToggleReader`. In `ardia-app/src/reader.rs` the six entry points (`toggle_reader_in`, `check_reader`, `recheck_reader_later`, `schedule_reader_check`, `note_reader_event`, `tend_readers`) and `call_reader` return early on Windows, so no reader script is injected and no check is scheduled; `menu_bridge/commands/content.rs` and the content-blocker picker path skip it too. Page text, PDF, Reading List and accessibility are untouched. Matrix: `reader-mode`, `readerFont`, `readerTextSize` and `toggleReader` set to `not-applicable:removed-in-windows-fork`. | done in this pass |
| R7 Telemetry local only | `ardia-telemetry` gains a local mode (`client::start_local` / `is_local`, `lib::start_local` / `start_probing_launch_local`): it never spawns the upload worker or upload-queue retry timer, skips queue load/persist/flush, returns `SKIPPED_POST` from `post_in`, skips the daily ping and `emit_usage`/journeys, while keeping the local store, local reading timer and never deleting or reading an old upload queue. On Windows `ardia-app/src/telemetry/mod.rs` starts in that mode with no network poster, and skips `daily::start_daily` and the hourly snapshot timer; `telemetry_snapshot::start`, `engine_cli_counts::start` and `telemetry_events::start` (top-apps launch capture and memory sampler) return early/are skipped, while native crash scanning (`report_native_crashes`), the panic hook, local freeze/slow diagnostics and the consent-change hook stay. `report.rs` forces the send dialog's sharing off and never calls `start_watch` on Windows, and the report sheet hides the 14-day watch checkbox (`crates/ardia-ui/src/report/sheet.rs`); manual feedback still works and is played back in the local log. `general.shareDiagnostics` is hidden on Windows (`When::ForkRemoved`) while `general.crashDetails` ("What's sent") stays so the local copy remains readable; old consent/settings keys are untouched. Engine check: `ArdiaTelemetry.post` at `scripts/windows/engine/src/ardia/win/webui/webui_host_calls.cc:305` and `WinTelemetryClient` in `webui_telemetry.cc:106,171` live in `WebUIHostView`, which `main.cc` only constructs when `WebUIShellSelected` is true (`--ardia-shell=webui` or no app library beside the exe, `webui_policy.h`). The GPUI build loads `ArdiaAppStart` from the app library beside the engine, so that shell, its WebUI host view and its telemetry client are not reachable there; the engine sources are left unchanged and no engine-side blocker is open. Matrix: no matrix key exists for telemetry/sharing cards. | done in this pass |
| R4 Little Ardia, R5 Peek | Untouched; kept as required. | kept |

Restore: revert the matching commit (`git revert <sha>`), rebuild; no data migration is involved because old keys and serialized values are never deleted. All Windows-only gates return the exact upstream behavior when the matching commit is reverted, except R10's reveal target (macOS/Linux keep `advanced.memorySaver`) and R12's forced-launch tests.

Second batch (optional levels 1–3, physical deletion): first batch complete; second batch retained. Reason: it is optional and not required for the first delivery; the shared crates and plugin/sync sources are still referenced on macOS/Linux/mobile and by tests, and the Windows dependency audit (`cargo tree` + full assembly/byte diff after each physical cut) could not be completed without local Rust builds. No second-batch file was deleted.

### M6 — performance work (partial)

- **First-frame observer** (the clearest 1000× candidate): `third_party/gpui/gpui/src/window.rs` adds `on_first_frame_presented` (fires once on the first successful submitted draw with timing, then unsubscribes); `crates/ardia-ui/src/launch_frames.rs` uses it instead of re-subscribing on every presented frame. Unit tests `first_frame_presented_fires_once_after_a_timed_presentation` (no-timing, failed submit, first success, persistent multi-observer) and `first_frame_presented_fires_once_in_3600_draws` (3,600 successful presentations → 1 first-frame callback, 3,600 persistent calls) run under `cargo test --locked -p gpui --lib -- first_frame_presented` in Fork Windows CI. A real display-link probe count is still not measured; no real-device number is claimed.
- Frame-drop, GPU/WARP matrix, startup/switch/new-tab/idle/memory targets and the 1000× receipts: not measured in this pass; no numbers are claimed.

### M7 — final build, soak and validation

- Candidate `ci-package` build of `6d37df2` (assembled from the bare engine copy of Chromium 159.0.8154.112, with uBlock Origin precompiled) passed the hidden-seat `smoke` and `captions` checks; file hashes: `Ardia.exe` `a416ba07275fead1a6904eb35235dcafa11f25fb0c5f60fd46b9c2b442d6a450`, `ArdiaApp.dll` `6aa90114cfe7eed02420a624ac22de1e9752fec5e664ac4cd7d7b09dc64878d8`, `chrome.dll` `0c0f6ffbaa996fc6334d0e6af1e92d515ae63bccc2ce19ab9215594e19a286d3`.
- Not completed in this pass: final `release` build, 2-hour short soak, 8-hour soak, the 20-pair performance matrix and X's independent re-run. Reason and unblock conditions are in the handoff report.

## 2. jisu / Thorium adoption table

| Idea | Decision | Reason and data |
| --- | --- | --- |
| Separate first-screen work from later work; on-demand work | Adopted in M6 first-frame observer only | Removes per-frame observer work; data: not measured |
| Duplicate-write removal | Kept for later | No verified measurement yet |
| Software-first rendering, second-level freeze, auto-closing pages, always-on prewarm | Not adopted | Would trade hardware acceleration, page state and idle power; owner's rules forbid trading reliability |
| Fixed build profile and repeated paired performance comparison | Adopted as method | Thorium-style fixed profile and A/B pairs in `scripts/benchmarks/windows-paired.mjs`; data: not measured |
| Engine-level compile flags, switching kernels, disabling security features, default network prediction, changing system GPU settings | Not adopted | Needs engine CI permissions and conflicts with safety/owner rules |

## 3. Upstream differences

- Only platform-boundary behavior differs: Windows caption placement (`crates/ardia-ui`), Windows fork availability/removal (see the table), the new fork-only `FORK/` docs, `docs/automation-extension/`, `scripts/windows/fork-check.ps1`, `scripts/windows/start-fork.ps1`, `scripts/windows/automation-policy-*.ps1`, `scripts/benchmarks/windows-paired.mjs(.test.mjs)`, and the sanitized `fork-notes/00-evidence.md` + `fork-notes/06-consensus-final.md`.
- macOS, Linux, iPhone and Android behavior is unchanged. `script/parity-check.mjs` baseline still passes.

## 4. Performance receipt

No verified measurements were collected in this pass. The 1000× statement is therefore: **no single item reached 1000× in this pass; whole-browser speed-up is not claimed.** The table placeholders below list what X should measure; no cell holds an invented number.

| Item | A measured | B measured | Ratio / percent | Reached 1000× | Reason / limit |
| --- | ---: | ---: | --- | --- | --- |
| First-frame observer callbacks per 3,600 draws | not measured | not measured | not measured | not measured | needs probe builds + display link |
| Startup (process → first content window / first usable / first local page) | not measured | not measured | not measured | not measured | needs real display link probe |
| Switch tab (to visible / input to first pixel / second animation frame) | not measured | not measured | not measured | not measured | needs real display link probe |
| New tab | not measured | not measured | not measured | not measured | needs real display link probe |
| Frame drops | not measured | not measured | not measured | not measured | needs real display link probe |
| Idle CPU / wakeups | not measured | not measured | not measured | not measured | needs Windows event tracing |
| 20 / 100 tabs and reclaimed memory | not measured | not measured | not measured | not measured | needs process-tree sampling |

## 5. Handoff report

`fork-handoff/REPORT.md` outside the repository lists each item's status, commands, evidence paths and blockers.
