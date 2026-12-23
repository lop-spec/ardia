import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, statSync, writeFileSync } from "node:fs";
import http from "node:http";
import { homedir } from "node:os";
import { join } from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
import { session } from "./scripts/lib/instance.mjs";
const [work, out] = process.argv.slice(2);
const scratch = mkdtempSync(join(work, "run-"));
const PORT = 8132, BUNDLE = "com.ardia.browser";
const data = join(homedir(), "Library/Application Support", BUNDLE), installed = join(homedir(), "Applications/Ardia.app");
mkdirSync(join(homedir(), "Applications"), { recursive: true });
const run = (cmd, args) => spawnSync(cmd, args, { encoding: "utf8" });
const mine = () => { if (process.env.PROOF_NO_FRONT) return; const said = run(join(work, "front"), [installed, "--mine"]); if (said.status !== 0) { console.log(`STOP: my own window isn't in front after the start: ${said.stdout?.trim()}`); process.exit(75); } };
const pids = () => run("pgrep", ["-f", `^${installed}/Contents/MacOS/`]).stdout.trim().split("\n").filter(Boolean).map(Number);
const all = () => run("pgrep", ["-f", installed]).stdout.trim().split("\n").filter(Boolean).map(Number);
const until = async (what, test, limit) => { for (const end = Date.now() + limit; Date.now() < end; await sleep(25)) { const v = await test(); if (v) return v; } throw new Error(`timed out: ${what}`); };
let first = {}, aside = 0, closing = false;
const setAside = (path) => { if (existsSync(path)) renameSync(path, join(scratch, `aside-${++aside}`)); };
http.createServer((req, res) => {
  const host = req.headers.host.split(".")[0];
  if (req.url.startsWith("/kept")) first[host] ??= req.url.endsWith("yes");
  res.writeHead(200, { "Content-Type": "text/html", "Cache-Control": "no-store" });
  if (req.url === "/closing") return res.end(closing ? "yes" : "no");
  res.end(`<title>q</title><script>fetch("/kept?" + (localStorage.getItem("a") ? "yes" : "no")); localStorage.setItem("a", "x"); setInterval(async () => { if (await (await fetch("/closing")).text() === "yes") window.close(); }, 400);</script>q`);
}).listen(PORT);
const closeWindows = async (pid) => {
  const count = () => {
    const said = run(join(work, "closeall"), [String(pid)]);
    if (said.status === 3) { console.log(`STOP: my own window isn't in front before the keystroke: ${said.stdout.trim()}`); process.exit(75); }
    return Number(said.stdout.trim().split(" ")[1]);
  };
  let left = count();
  if (left === 0) return left;
  closing = true;
  for (let n = 0; n < 6 && left > 0; n++) { await sleep(700); left = count(); }
  return left;
};
const hosts = ["q0", "q1", "q2"];
const saved = JSON.stringify(session({ windows: hosts.map((_, i) => ({ frame: [20 + i * 60, 40 + i * 40, 600, 500] })), tabs: hosts.map((h, i) => ({ id: h, windowId: `w${i + 1}`, url: `http://${h}.localhost:${PORT}/`, title: h })), settings: { defaultProfileId: "default", onboardingCompleted: true, restoreSession: true, warnBeforeQuitting: false, warnBeforeClosingWindow: false } }));
const kinds = process.env.QUIT_KINDS.split(",").map((k) => k.split(":"));
const apps = process.env.QUIT_APPS.split(","), rounds = Math.max(0, ...kinds.map(([, count]) => Number(count)));
const place = (name, what) => join(scratch, `${what}-${name}`);
let current = null, starts = 0;
const use = (name) => {
  if (current === name) return;
  if (current) { renameSync(installed, place(current, "app")); renameSync(data, place(current, "data")); }
  renameSync(place(name, "app"), installed); renameSync(place(name, "data"), data);
  current = name;
};
const start = async (name) => {
  use(name);
  writeFileSync(join(data, "session.json"), saved);
  first = {}; closing = false;
  const log = join(out, `quit-${name}-${++starts}.app.log`);
  execFileSync("open", ["-n", "--stdout", log, "--stderr", log, installed, "--args", "--disable-features=MediaRouter", "--enable-logging=stderr", "--vmodule=profile_manager=1"]);
  const pid = await until("the app", () => pids()[0], 30000);
  return { pid, log, at: Date.now() };
};
const pages = () => until("the pages", () => Object.keys(first).length >= 2, 40000);
const quit = async (pid) => {
  await until("the quit request", () => run(join(work, "quit"), [String(pid)]).stdout.includes("sent"), 15000);
  const asked = Date.now();
  await until("the quit", () => !pids().includes(pid), 30000);
  return Date.now() - asked;
};
const crashFolder = join(homedir(), "Library/Logs/DiagnosticReports");
const crashReports = (since) => (existsSync(crashFolder) ? readdirSync(crashFolder).filter((f) => f.startsWith("Ardia-") && statSync(join(crashFolder, f)).mtimeMs >= since) : []);
const killAll = async () => { for (const p of pids()) try { process.kill(p, "SIGKILL"); } catch {} await sleep(2000); };
const exitType = () => { try { return JSON.parse(readFileSync(join(data, "Chromium/Default/Preferences"), "utf8")).profile.exit_type; } catch (error) { return error.code ?? "unreadable"; } };
setAside(installed); setAside(data);
for (const name of apps) {
  execFileSync("ditto", [join(work, name, "Ardia.app"), place(name, "app")]);
  mkdirSync(place(name, "data"));
  writeFileSync(join(place(name, "data"), "onboarding.json"), JSON.stringify({ version: 1, completedAt: 1, introMusicMuted: true }));
}
if (rounds) for (const name of apps) try { const { pid } = await start(name); await pages(); await sleep(6000); await quit(pid); } catch (error) { console.log(`${name}: ERROR in the first start: ${error.message}`); await killAll(); }
const footprint = () => {
  let kb = 0;
  const each = all();
  for (const p of each) kb += Number(run("ps", ["-o", "rss=", "-p", String(p)]).stdout.trim() || 0);
  const report = run("footprint", ["--skip", ...each.flatMap((p) => ["-p", String(p)])]).stdout;
  const main = pids()[0], own = main ? Math.round(Number(run("ps", ["-o", "rss=", "-p", String(main)]).stdout.trim()) / 1024) : 0;
  const said = run("footprint", each.map(String)).stdout, total = /Summary Footprint: ([0-9.]+) (KB|MB|GB)/.exec(said) ?? /Footprint: ([0-9.]+) (KB|MB|GB)/.exec(said);
  const mb = total ? Math.round(Number(total[1]) * { KB: 1 / 1024, MB: 1, GB: 1024 }[total[2]]) : null;
  return { processes: each.length, sharedCountedOnceMB: mb, mainRss: own, rss: Math.round(kb / 1024), footprint: (report.match(/^\s*Total(?: Footprint)?:?.*$/im) ?? report.match(/Footprint:.*$/m) ?? ["?"])[0].trim() };
};
const memory = async (name, round) => {
  const seen = [];
  for (const n of [round]) {
    try {
      const one = await start(name);
      await pages(); await sleep(4000);
      const before = footprint();
      const left = await closeWindows(one.pid);
      await sleep(Number(process.env.QUIT_MEMORY_WAIT ?? 20000));
      const after = footprint();
      seen.push(after.rss);
      console.log(`${name} memory ${n}: with windows ${JSON.stringify(before)}; ${left} windows left, later ${JSON.stringify(after)}; profiles unloaded so far ${(readFileSync(one.log, "utf8").match(/Unloading profile /g) ?? []).length}`);
      await quit(one.pid);
    } catch (error) { console.log(`${name} memory ${n}: ERROR ${error.message}`); for (const p of pids()) try { process.kill(p, "SIGKILL"); } catch {} await sleep(2000); }
  }
};
const results = {}, loads = {};
const report = () => {
  for (const name of apps) if (loads[name]) console.log(`${name}, engines alternating: a profile was unloaded in ${loads[name].twice} of ${loads[name].starts} starts`);
  for (const [kind] of kinds) for (const name of apps) {
    const r = results[`${name} ${kind}`]; if (!r) continue;
    const sorted = r.times.toSorted((a, b) => a - b);
    console.log(`${name} quit ${kind}: ${JSON.stringify(r.tally)}; quit took ms ${sorted.join(" ")}; over 1 s: ${sorted.filter((v) => v > 1000).length} of ${sorted.length}; how Chromium says it ended: ${JSON.stringify(r.types)}`);
  }
};
for (let n = 1; n <= rounds; n++) for (const [kind, count] of kinds) {
  if (n > Number(count)) continue;
  for (const name of n % 2 ? apps : apps.toReversed()) {
    const r = results[`${name} ${kind}`] ??= { times: [], types: {}, tally: { cycles: 0, errors: 0, helpersLeft: 0, lostNext: 0, stillOpen: 0, notRun: 0 } };
    try {
      const one = await start(name);
      const age = /^a(\d+)$/.exec(kind)?.[1];
      if (age) await sleep(Math.max(0, one.at + Number(age) * 1000 - Date.now()));
      else if (kind === "restore") await sleep((n % 6) * 120);
      else if (/^m\d+$/.test(kind)) await sleep(Math.max(0, one.at + Number(kind.slice(1)) - Date.now()));
      else {
        await pages(); await sleep(1200);
        const left = await closeWindows(one.pid);
        if (left !== 0) { r.tally.stillOpen++; r.tally.notRun++; console.log(`${name} ${kind} ${n}: ${left} windows still open, so this isn't a quit without windows`); await quit(one.pid); continue; }
        await sleep(1500);
      }
      const took = await quit(one.pid);
      const reports = crashReports(one.at), ended = /the engine is shutting down/.test(readFileSync(one.log, "utf8"));
      if (reports.length || !ended) { r.tally.notNormal = (r.tally.notNormal ?? 0) + 1; throw new Error(`that was no normal quit: ${ended ? "" : "no shutdown in its log"} ${reports.join(" ") || "no crash report yet"}`); }
      r.times.push(took);
      if (took > 1000) console.log(`${name} ${kind} ${n}: slow quit, ${took} ms`);
      const type = exitType(); r.types[type] = (r.types[type] ?? 0) + 1;
      const old = new Set(all());
      const two = await start(name);
      await pages();
      mine();
      if (all().some((p) => old.has(p))) { r.tally.helpersLeft++; console.log(`${name} ${kind} ${n}: a process of the last run is still there`); }
      if (Object.values(first).includes(false)) { r.tally.lostNext++; console.log(`${name} ${kind} ${n}: PAGE STORAGE LOST at the next start`); }
      await sleep(800);
      const count = loads[name] ??= { starts: 0, twice: 0 };
      count.starts++;
      if (/Unloading profile /.test(readFileSync(two.log, "utf8"))) { count.twice++; console.log(`${name} ${kind} ${n}: Chromium unloaded a profile in this start`); }
      await quit(two.pid);
      r.tally.cycles++;
    } catch (error) { r.tally.errors++; console.log(`${name} ${kind} ${n}: ERROR ${error.message}`); await killAll(); }
  }
  if (kind === kinds.at(-1)[0]) console.log(`round ${n} of ${rounds} done`);
}
report();
for (let round = 1; round <= Number(process.env.QUIT_MEMORY ?? 0); round++) for (const name of round % 2 ? apps : apps.toReversed()) await memory(name, round);
setAside(installed); setAside(data);
process.exit(0);
