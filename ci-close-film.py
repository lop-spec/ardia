import base64, importlib.machinery, importlib.util, os, pathlib, re, subprocess, time
loader = importlib.machinery.SourceFileLoader("film", "scripts/agent/film-android")
film = importlib.util.module_from_spec(importlib.util.spec_from_loader("film", loader)); loader.exec_module(film)
assert film.on_a_github_hosted_runner()
film.OUT.mkdir(parents=True, exist_ok=True)
sdk = pathlib.Path(os.environ["ANDROID_HOME"])
os.environ["PATH"] = f"{sdk / 'platform-tools'}:{pathlib.Path.home() / '.cargo/bin'}:{os.environ['PATH']}"
os.environ.update(JAVA_HOME=os.environ["JAVA_HOME_17_X64"], ARDIA_MOBILE_PROFILE="mobile-ci")
film.run(["sudo", "chmod", "666", "/dev/kvm"]); film.run(["sudo", "rm", "-rf", "/usr/share/dotnet", "/opt/ghc", "/usr/local/share/boost"])
prepare, device = film.PREPARE_SOURCE.read_text(), film.Device()
image = film.install_sdk(sdk, "35")
import subprocess as sp, threading, http.server, gzip
gradle = film.ROOT / "apps/android/app/build.gradle.kts"; gradle_kept = gradle.read_text()
transport = film.ROOT / "packages/phone/android/src/main/java/com/ardia/browser/HttpDownloadTransport.kt"
OLD = gzip.decompress(base64.b64decode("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")).decode()
START = "    private fun newClient(): OkHttpClient {\n        return builder()\n"
SLOW = """    private fun newClient(): OkHttpClient {
        val began = System.nanoTime()
        val ready = builder()
        android.util.Log.w("FilmAndroid", "connection set up in ${(System.nanoTime() - began) / 1_000_000} ms")
        Thread.sleep(10_000)
        return ready
"""
def slowed(text): assert text.count(START) == 1; return text.replace(START, SLOW)
fixed = transport.read_text(); assert "lazy { newClient() }" in fixed and "lazy { newClient() }" not in OLD
transport.write_text(slowed(fixed)); builds = {"with the fix": film.build("after", prepare)}
gradle.write_text(gradle_kept); transport.write_text(slowed(OLD)); builds["before"] = film.build("before", prepare)
class Site(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        file = self.path.startswith("/report.zip")
        body = b"0" * 200000 if file else b"<!doctype html><meta name=viewport content='width=device-width'><title>Files</title><body style='font:26px sans-serif;padding:60px 24px'><h2>Files page</h2><p><a style='font-size:34px' href=/report.zip>Get the report</a>"
        self.send_response(200); self.send_header("Content-Type", "application/zip" if file else "text/html"); self.send_header("Content-Length", str(len(body)))
        if file: self.send_header("Content-Disposition", "attachment; filename=report.zip"); requests.append(time.time())
        self.end_headers(); self.wfile.write(body)
    def log_message(self, *args): pass
requests = []
threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 8765), Site).serve_forever, daemon=True).start()
film.run(["./gradlew", "--stop"], film.OUT / "stop.log", cwd=film.ROOT / "apps/android")
film.boot(sdk, image, device)
film.until(lambda: "launcher" in device.shell("dumpsys window | grep mCurrentFocus", may_fail=True).lower(), 90)
shots = film.OUT / "close"
def do(verb, value=""):
    try: problem = device.step(verb, value, shots)
    except film.DeviceError as error: problem = str(error)
    if problem: print("STEP", verb, value, "->", problem[:300])
    return not problem
def texts(): return [t for n in device.screen().iter("node") for t in (n.get("content-desc"), n.get("text")) if t]

def spot(label, seconds=25):
    seen = {}
    def there(): seen["at"] = film.found(device.screen(), label); return seen["at"]
    if not film.until(there, seconds): raise RuntimeError(f"no {label!r}, only {texts()[:20]}")
    return seen["at"]
def tap(at): device.shell(f"input tap {at[0]} {at[1]}")
def hold(at): device.shell(f"input swipe {at[0]} {at[1]} {at[0]} {at[1]} 800")
def log(pattern): return re.findall(pattern, device.shell("logcat -d", 60, may_fail=True))
def files_page():
    film.prepare_app(device, "after", apks, []); device.adb("reverse", "tcp:8765", "tcp:8765"); device.shell("logcat -c", may_fail=True)
    device.shell(f"am start -W -n {film.LAUNCHER}"); time.sleep(4)
    device.shell(f"am start -W -a android.intent.action.VIEW -d 'http://localhost:8765/start' -p {film.PACKAGE}"); spot("Files page")
    tap(spot("Page Menu")); time.sleep(1); tap(spot("New Incognito Tab")); time.sleep(2)
    device.shell("input text http://localhost:8765/files"); time.sleep(1.5); device.shell("input keyevent ENTER")
    return spot("Get the report")
for title, side in (("before", "before"), ("with the fix", "after")):
    apks = builds[title]; at = {}
    at["link"] = files_page(); tap(at["link"]); time.sleep(1.5); spot("Download File?")
    nodes = [n for n in device.screen().iter("node") if n.get("text") == "Download"]
    left, top, right, bottom = map(int, re.findall(r"-?\d+", nodes[-1].get("bounds"))); at["confirm"] = ((left + right) // 2, (top + bottom) // 2)
    tap(spot("Cancel")); time.sleep(1); at["tabs"] = spot("Tabs, "); tap(at["tabs"]); time.sleep(2)
    at["incognito"] = spot("Incognito, On"); hold(at["incognito"]); time.sleep(1); at["close"] = spot("Close Incognito Tabs"); device.shell("input keyevent BACK"); time.sleep(1)
    print("  spots:", at)
    files_page(); time.sleep(2); requests.clear(); device.shell("rm -f /sdcard/film.mp4; logcat -c", may_fail=True)
    recorder = sp.Popen(["adb", "-s", f"emulator-{film.PORT}", "shell", "screenrecord --size 720x1560 --bit-rate 6000000 --time-limit 60 /sdcard/film.mp4"]); time.sleep(2)
    tap(at["link"]); time.sleep(1.5); tap(at["confirm"]); began = time.time(); time.sleep(0.8)
    tap(at["tabs"]); time.sleep(1.5); hold(at["incognito"]); time.sleep(0.7); tap(at["close"]); closed = time.time() - began
    time.sleep(14)
    device.shell("pkill -INT screenrecord", may_fail=True); recorder.wait(timeout=30)
    device.adb("pull", "/sdcard/film.mp4", str(film.OUT / f"{side}.mp4"), limit=120)
    print("CASE", side); print("  closed", round(closed, 1), "s after Download | real set-up:", log(r"connection set up in \d+ ms"), "| frames missed:", log(r"Skipped (\d+) frames"), "| requests after closing:", len(requests), "| on screen:", texts()[:6])
device.adb("emu", "kill", may_fail=True)
