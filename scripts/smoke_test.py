#!/usr/bin/env python3
"""Use a packaged Zen ESR build like a person would, and fail if anything is broken.

Usage: scripts/smoke_test.py <release .tar.xz | extracted zen dir>
           --ui-version 1.21.9b --firefox-version 153.9.0esr [--screenshot out.png]

Runs headless with a throwaway profile and drives the browser through Marionette.
Standard library only. Exit code 0 means every check passed.
"""
import argparse, base64, functools, http.server, json, os, shutil, socket
import subprocess, sys, tempfile, threading, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VIDEO = ROOT / "engine/dom/media/test/gizmo.webm"
LIVE_SITES = ["https://www.mozilla.org/", "https://www.wikipedia.org/", "https://example.com/"]
PAGE = """<!doctype html><title>smoke page</title><h1 id=h>hello</h1>
<script>document.getElementById('h').textContent = 'js ' + [1,2,3].map(x => x*2).join('-');</script>"""
VIDEO_PAGE = "<!doctype html><title>video</title><video id=v src=video.webm muted loop></video>"


class Marionette:
    def __init__(self, port, proc, timeout=120):
        self.n = 0
        end = time.time() + timeout
        while True:
            if proc.poll() is not None:
                raise RuntimeError(f"browser exited during startup with code {proc.returncode}")
            try:
                self.s = socket.create_connection(("127.0.0.1", port), timeout=120)
                break
            except OSError:
                if time.time() > end:
                    raise RuntimeError("browser did not accept a connection")
                time.sleep(0.5)
        self._read()

    def _read(self):
        size = b""
        while True:
            c = self.s.recv(1)
            if not c:
                raise RuntimeError("browser closed the connection (crash?)")
            if c == b":":
                break
            size += c
        data, want = b"", int(size)
        while len(data) < want:
            chunk = self.s.recv(want - len(data))
            if not chunk:
                raise RuntimeError("browser closed the connection (crash?)")
            data += chunk
        return json.loads(data)

    def cmd(self, name, **params):
        self.n += 1
        msg = json.dumps([0, self.n, name, params]).encode()
        self.s.sendall(str(len(msg)).encode() + b":" + msg)
        _, _, err, res = self._read()
        if err:
            raise RuntimeError(f"{name}: {err.get('error')}: {err.get('message')}")
        return res.get("value") if isinstance(res, dict) and set(res) == {"value"} else res

    def js(self, script, *args, chrome=False):
        self.cmd("Marionette:SetContext", value="chrome" if chrome else "content")
        try:
            return self.cmd("WebDriver:ExecuteScript", script=script, args=list(args))
        finally:
            self.cmd("Marionette:SetContext", value="content")

    def wait(self, script, chrome=False, timeout=60):
        end = time.time() + timeout
        while time.time() < end:
            if self.js(script, chrome=chrome):
                return True
            time.sleep(0.5)
        return False


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("build", type=Path)
    ap.add_argument("--ui-version", required=True)
    ap.add_argument("--firefox-version", required=True)
    ap.add_argument("--screenshot", type=Path)
    a = ap.parse_args()
    milestone = a.firefox_version.removesuffix("esr")

    failures = []

    def check(name, fn):
        try:
            detail = fn()
            ok = detail is not False
        except Exception as e:  # any error is a failed check
            ok, detail = False, e
        print(f"  {'ok  ' if ok else 'FAIL'} {name}" + (f": {detail}" if detail not in (True, False, None) else ""), flush=True)
        if not ok:
            failures.append(name)

    tmp = Path(tempfile.mkdtemp(prefix="zen-smoke-"))
    proc = None
    try:
        app = a.build
        if app.is_file():
            subprocess.run(["tar", "-xJf", str(app), "-C", str(tmp)], check=True)
            app = tmp / "zen"

        web = tmp / "web"
        web.mkdir()
        (web / "index.html").write_text(PAGE)
        (web / "video.html").write_text(VIDEO_PAGE)
        shutil.copy(VIDEO, web / "video.webm")

        class Quiet(http.server.SimpleHTTPRequestHandler):
            def log_message(self, *_):
                pass

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=str(web)))
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{httpd.server_port}"

        port = free_port()
        prof = tmp / "profile"
        prof.mkdir()
        (prof / "user.js").write_text(
            f'user_pref("marionette.port", {port});\n'
            'user_pref("zen.welcome-screen.seen", true);\n'
            'user_pref("media.autoplay.default", 0);\n')
        env = {k: v for k, v in os.environ.items() if k not in ("DISPLAY", "WAYLAND_DISPLAY")}
        env.update(HOME=str(tmp), MOZ_HEADLESS_WIDTH="1400", MOZ_HEADLESS_HEIGHT="900")
        log = open(tmp / "browser.log", "wb")
        proc = subprocess.Popen([str(app / "zen"), "--headless", "--marionette", "--remote-allow-system-access", "--no-remote",
                                 "--profile", str(prof)], env=env, stdout=log, stderr=log)
        m = Marionette(port, proc)
        m.cmd("WebDriver:NewSession", pageLoadStrategy="normal")
        m.cmd("WebDriver:SetTimeouts", pageLoad=90000, script=60000)

        def versions():
            ui, ff = m.js("return [Services.appinfo.version, Services.appinfo.platformVersion]", chrome=True)
            if (ui, ff) != (a.ui_version, milestone):
                raise RuntimeError(f"got UI {ui} on Firefox {ff}, expected {a.ui_version} on {milestone}")
            return f"UI {ui} on Firefox {ff}"

        def zen_ui():
            return m.wait("""return !!window.gZenWorkspaces && !!document.getElementById('navigator-toolbox')
                && !!document.getElementById('urlbar') && document.documentElement.getBoundingClientRect().width > 0""", chrome=True)

        def updates_off():
            return m.js("return !Services.policies.isAllowed('appUpdate')", chrome=True)

        def local_page():
            m.cmd("WebDriver:Navigate", url=base + "/index.html")
            got = m.js("return document.getElementById('h').textContent")
            return got == "js 2-4-6"

        def tabs():
            first = m.cmd("WebDriver:GetWindowHandle")
            new = m.cmd("WebDriver:NewWindow", type="tab", focus=True)["handle"]
            m.cmd("WebDriver:SwitchToWindow", handle=new)
            m.cmd("WebDriver:Navigate", url=base + "/index.html?second")
            if not m.js("return location.search") == "?second" or len(m.cmd("WebDriver:GetWindowHandles")) < 2:
                return False
            m.cmd("WebDriver:CloseWindow")
            m.cmd("WebDriver:SwitchToWindow", handle=first)
            return m.js("return document.title") == "smoke page"

        def settings():
            m.cmd("WebDriver:Navigate", url="about:preferences")
            return m.wait("return document.querySelectorAll('#mainPrefPane > *').length > 5")

        def video():
            m.cmd("WebDriver:Navigate", url=base + "/video.html")
            m.js("document.getElementById('v').play()")
            if not m.wait("const v = document.getElementById('v'); return v.currentTime > 1 && v.videoWidth > 0", timeout=45):
                raise RuntimeError(m.js("const v = document.getElementById('v'); return `t=${v.currentTime} state=${v.readyState} error=${v.error && v.error.message}`"))

        def live_site():
            errs = []
            for url in LIVE_SITES:
                try:
                    m.cmd("WebDriver:Navigate", url=url)
                    if m.js("return location.protocol === 'https:' && document.body.innerText.length > 50"):
                        return url
                    errs.append(f"{url}: empty page")
                except RuntimeError as e:
                    errs.append(f"{url}: {e}")
            raise RuntimeError("; ".join(errs))

        def screenshot():
            m.cmd("Marionette:SetContext", value="chrome")
            try:
                png = base64.b64decode(m.cmd("WebDriver:TakeScreenshot", full=False))
            finally:
                m.cmd("Marionette:SetContext", value="content")
            if a.screenshot:
                a.screenshot.write_bytes(png)
            if len(png) < 10000:
                raise RuntimeError(f"window looks blank ({len(png)} bytes)")
            return f"{len(png)} bytes"

        def clean_exit():
            m.cmd("Marionette:Quit", flags=["eAttemptQuit"])
            code = proc.wait(timeout=90)
            if code != 0:
                raise RuntimeError(f"exit code {code}")

        check("versions", versions)
        check("Zen interface loads", zen_ui)
        check("built-in updates are off", updates_off)
        check("page and JavaScript", local_page)
        check("open, switch and close tabs", tabs)
        check("settings page", settings)
        check("video playback", video)
        check("live HTTPS site", live_site)
        check("window is drawn", screenshot)
        check("clean exit", clean_exit)
    except Exception as e:
        print(f"  FAIL could not run the browser: {e}")
        failures.append("startup")
    finally:
        if proc and proc.poll() is None:
            proc.kill()
            proc.wait()
        if failures and (tmp / "browser.log").exists():
            print("--- last browser output ---")
            print("\n".join((tmp / "browser.log").read_text(errors="replace").splitlines()[-15:]))
        shutil.rmtree(tmp, ignore_errors=True)

    print(f"smoke test: {'FAILED (' + ', '.join(failures) + ')' if failures else 'passed'}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
