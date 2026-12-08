import argparse
import ipaddress
import json
import os
import platform
import plistlib
import re
import shutil
import socket
import subprocess
import tempfile
import threading
import time
import uuid
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


WINDOWS = platform.system() == "Windows"
MODES = ("302", "script")
WINDOWS_BROWSERS = {
    "Edge": ("Microsoft/Edge/Application/msedge.exe", "Microsoft.Edge"),
    "Chrome": ("Google/Chrome/Application/chrome.exe", "Google.Chrome"),
    "360": ("360/360se6/Application/360se.exe", "360.360SE"),
    "QQ": ("Tencent/QQBrowser/QQBrowser.exe", "Tencent.QQBrowser"),
}


def powershell(command, **kwargs):
    return subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command],
        **kwargs,
    )


def capture(path):
    if WINDOWS:
        capture_script = r"""
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$bounds = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$bitmap = New-Object Drawing.Bitmap($bounds.Width, $bounds.Height)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
try {
  $graphics.CopyFromScreen($bounds.X, $bounds.Y, 0, 0, $bitmap.Size)
  $bitmap.Save($env:PROBE_SCREENSHOT, [Drawing.Imaging.ImageFormat]::Png)
} finally {
  $graphics.Dispose()
  $bitmap.Dispose()
}
Get-Process | Where-Object MainWindowTitle | Select-Object ProcessName,MainWindowTitle |
  ConvertTo-Json | Set-Content -Encoding UTF8 ($env:PROBE_SCREENSHOT + '.windows.json')
"""
        result = powershell(capture_script, env={**os.environ, "PROBE_SCREENSHOT": str(path)}, timeout=15)
    else:
        result = subprocess.run(["screencapture", "-x", str(path)], timeout=15)
    return result.returncode == 0 and path.is_file() and path.stat().st_size > 0


def firewall_state(evidence):
    if WINDOWS:
        command = (
            "Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,ProductType | Format-List; "
            "Get-NetFirewallProfile | Select-Object Name,Enabled,NotifyOnListen,DefaultInboundAction | Format-Table; "
            "Get-NetConnectionProfile | Select-Object NetworkCategory | Format-Table"
        )
        with evidence.open("w", encoding="utf-8") as output:
            powershell(command, stdout=output, stderr=subprocess.STDOUT, check=True, timeout=25)
        return
    firewall = "/usr/libexec/ApplicationFirewall/socketfilterfw"
    with evidence.open("w", encoding="utf-8") as output:
        for option in ("--getglobalstate", "--getallowsigned", "--getstealthmode", "--getblockall"):
            subprocess.run([firewall, option], check=True, stdout=output, stderr=subprocess.STDOUT)


def find_windows_browser(name):
    relative, _ = WINDOWS_BROWSERS[name]
    roots = [os.environ.get(key) for key in ("ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA", "ProgramW6432")]
    for root in filter(None, roots):
        for prefix in ("", "Programs"):
            candidate = Path(root, prefix, relative)
            if candidate.is_file():
                return candidate
            if name == "QQ":
                installed = sorted(candidate.parent.glob("*/QQBrowser.exe"), reverse=True)
                if installed:
                    return installed[0]
    return None


def windows_browser(name, evidence):
    path = find_windows_browser(name)
    if not path and name != "Edge" and shutil.which("winget"):
        _, package = WINDOWS_BROWSERS[name]
        with (evidence / f"install-{name}.log").open("w", encoding="utf-8") as output:
            try:
                subprocess.run(
                    ["winget", "install", "--id", package, "--exact", "--source", "winget",
                     "--silent", "--disable-interactivity", "--accept-source-agreements", "--accept-package-agreements"],
                    stdout=output, stderr=subprocess.STDOUT, timeout=115,
                )
            except subprocess.TimeoutExpired:
                output.write("\nInstaller timed out.\n")
        path = find_windows_browser(name)
    if not path:
        return None, None
    result = powershell(
        "(Get-Item -LiteralPath $env:PROBE_BROWSER).VersionInfo.ProductVersion",
        env={**os.environ, "PROBE_BROWSER": str(path)}, capture_output=True, text=True, check=True, timeout=15,
    )
    return path, result.stdout.strip()


def mac_browser(name):
    application = Path("/Applications", name + ".app")
    if not application.is_dir() and name == "Safari":
        application = Path("/System/Applications/Safari.app")
    info = application / "Contents/Info.plist"
    if not info.is_file():
        return None, None
    metadata = plistlib.loads(info.read_bytes())
    executable = application / "Contents/MacOS" / metadata["CFBundleExecutable"]
    return (application if name == "Safari" else executable), metadata["CFBundleShortVersionString"]


def wait_for_path(path, timeout):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if path.is_file() and path.stat().st_size:
            return path.read_text(encoding="utf-8").strip()
        time.sleep(0.15)
    return None


def port_closed(address):
    host, port = address.rsplit(":", 1)
    if WINDOWS:
        result = powershell(
            "if (Get-NetTCPConnection -State Listen -LocalAddress 127.0.0.1 "
            f"-LocalPort {int(port)} -ErrorAction SilentlyContinue) {{ 'listening' }} else {{ 'closed' }}",
            check=True, capture_output=True, text=True, timeout=15,
        )
        return result.stdout.strip() == "closed"
    try:
        with socket.create_connection((host, int(port)), timeout=2):
            return False
    except ConnectionRefusedError:
        return True


def run_receiver(listener, directory, timeout):
    if WINDOWS:
        return subprocess.Popen([str(listener), str(directory), timeout])
    subprocess.run(["open", "-n", "-a", str(listener), "--args", str(directory), timeout], check=True, timeout=12)
    return None


def navigate(browser, path, profile, url):
    if browser == "Safari":
        subprocess.run(["open", "-a", str(path), url], check=True, timeout=12)
        return None
    return subprocess.Popen(
        [str(path), f"--user-data-dir={profile}", "--no-first-run", "--no-default-browser-check", "--new-window", url],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )


def finish_process(process):
    if process is not None and process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()


@contextmanager
def resolve_tunnel_host(origin, evidence):
    host = urlsplit(origin).hostname
    try:
        socket.getaddrinfo(host, 443, socket.AF_INET)
    except socket.gaierror:
        pass
    else:
        yield
        return

    # Resolve only this temporary public hostname via its provider's public resolver.
    # The browser still connects to Cloudflare over HTTPS and validates the usual certificate.
    curl = "curl.exe" if WINDOWS else "/usr/bin/curl"
    result = subprocess.run(
        [curl, "--fail", "--silent", "--show-error", "--max-time", "8", "-H", "accept: application/dns-json",
         f"https://cloudflare-dns.com/dns-query?name={host}&type=A"],
        capture_output=True, text=True, check=True,
    )
    addresses = [
        ipaddress.ip_address(item["data"])
        for item in json.loads(result.stdout).get("Answer", [])
        if item["type"] == 1
    ]
    address = next((value for value in addresses if value.is_global), None)
    if address is None:
        raise RuntimeError("The public resolver did not return a global address for the HTTPS fixture")

    (evidence / "public-dns.txt").write_text(f"System resolver failed; public DNS resolved {host} to {address}\n")
    marker = "auto-connect-probe-" + uuid.uuid4().hex
    entry = f"\n{address} {host} # {marker}\n".encode("ascii")
    hosts = Path(os.environ["SystemRoot"], "System32/drivers/etc/hosts") if WINDOWS else Path("/etc/hosts")
    if WINDOWS:
        with hosts.open("ab") as output:
            output.write(entry)
    else:
        subprocess.run(["sudo", "/usr/bin/tee", "-a", str(hosts)], input=entry, check=True,
                       stdout=subprocess.DEVNULL)
    try:
        yield
    finally:
        current = hosts.read_bytes()
        if entry in current:
            restored = current.replace(entry, b"", 1)
            if WINDOWS:
                hosts.write_bytes(restored)
            else:
                subprocess.run(["sudo", "/usr/bin/tee", str(hosts)], input=restored, check=True,
                               stdout=subprocess.DEVNULL)
        if marker.encode("ascii") in hosts.read_bytes():
            raise RuntimeError("Could not restore the test runner's hosts file")


class PublicFixture(BaseHTTPRequestHandler):
    registrations = {}
    requests_seen = set()

    def log_message(self, format, *args):
        pass

    def do_GET(self):
        if self.path == "/health":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"auto-connect test ready")
            return
        registration = self.registrations.get(self.path)
        if registration is None:
            self.send_error(404)
            return
        self.requests_seen.add(self.path)
        mode, loopback = registration
        self.send_response(302 if mode == "302" else 200)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        if mode == "302":
            self.send_header("Location", loopback)
            self.end_headers()
        else:
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            html = "<!doctype html><title>Public HTTPS script test</title><script>location.assign(" + json.dumps(loopback) + ")</script>"
            self.wfile.write(html.encode())


@contextmanager
def public_origin(tunnel, server, evidence):
    log = evidence / "tunnel.log"
    with log.open("wb") as output:
        process = subprocess.Popen(
            [str(tunnel), "tunnel", "--no-autoupdate", "--protocol", "http2", "--url",
             f"http://127.0.0.1:{server.server_port}"],
            stdout=output, stderr=subprocess.STDOUT,
        )
    try:
        timeout = time.monotonic() + 80
        while time.monotonic() < timeout and process.poll() is None:
            output = log.read_text(errors="replace")
            match = re.search(r"https://[a-z0-9-]+\.trycloudflare\.com", output)
            if match and "Registered tunnel connection" in output:
                origin = match.group(0)
                with resolve_tunnel_host(origin, evidence):
                    verify_public_health(origin, evidence, timeout)
                    yield origin
                    return
            time.sleep(0.8)
        raise RuntimeError("Public HTTPS origin unavailable; see tunnel.log")
    finally:
        finish_process(process)


def verify_public_health(origin, evidence, timeout):
    readiness = evidence / "public-readiness.log"
    while time.monotonic() < timeout:
        result = subprocess.run(
            ["curl.exe" if WINDOWS else "/usr/bin/curl", "--ipv4", "--fail", "--silent",
             "--show-error", "--max-time", "5", origin + "/health"], capture_output=True,
        )
        with readiness.open("ab") as output:
            output.write(result.stderr + result.stdout[:300] + b"\n")
        if result.returncode == 0 and result.stdout == b"auto-connect test ready":
            return
        time.sleep(0.8)
    raise RuntimeError("Public HTTPS origin unavailable; see public-readiness.log")


def run_case(evidence, listener, origin, browser, path, mode):
    directory = evidence / f"{browser.replace(' ', '-')}-{mode}"
    directory.mkdir()
    profile = tempfile.TemporaryDirectory(prefix="loopback-browser-", ignore_cleanup_errors=True)
    receiver = run_receiver(listener, directory, "35s")
    browser_process = None
    result = {"mode": mode}
    try:
        address = wait_for_path(directory / "address", 10)
        if not address or not address.startswith("127.0.0.1:"):
            raise RuntimeError("Receiver did not bind IPv4 loopback")
        fixture_path = "/" + uuid.uuid4().hex
        PublicFixture.registrations[fixture_path] = (
            mode, f"http://{address}/callback?code=synthetic-code&state=synthetic-state",
        )
        browser_process = navigate(browser, path, Path(profile.name), origin + fixture_path)
        screenshots = []
        for delay in (2, 4, 6):
            time.sleep(delay)
            filename = directory / f"desktop-{len(screenshots) + 1}.png"
            try:
                screenshots.append(capture(filename))
            except (OSError, subprocess.TimeoutExpired):
                screenshots.append(False)
        closed = wait_for_path(directory / "closed", 28)
        result.update(
            public_page_reached=fixture_path in PublicFixture.requests_seen,
            callback_received=(directory / "received").is_file(),
            listener_exit=closed,
            port_closed=port_closed(address),
            screenshots=screenshots,
        )
        result["result"] = (
            "pass" if result["public_page_reached"] and result["callback_received"] and
            closed == "callback" and result["port_closed"]
            else "fail" if result["public_page_reached"] else "unverified"
        )
    finally:
        finish_process(browser_process)
        finish_process(receiver)
        profile.cleanup()
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--listener", type=Path, required=True)
    parser.add_argument("--tunnel", type=Path, required=True)
    args = parser.parse_args()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        parser.error("Run on a disposable GitHub Actions desktop runner")
    args.evidence.mkdir(exist_ok=True, parents=True)
    evidence, listener = args.evidence.resolve(), args.listener.resolve()
    firewall_state(evidence / "firewall-default.txt")
    if not WINDOWS and "disabled" in (evidence / "firewall-default.txt").read_text().lower():
        subprocess.run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "on"], check=True)
    firewall_state(evidence / "firewall-test.txt")
    try:
        timeout_case = evidence / "listener-timeout"
        timeout_case.mkdir()
        receiver = run_receiver(listener, timeout_case, "3s")
        address = wait_for_path(timeout_case / "address", 10)
        reason = wait_for_path(timeout_case / "closed", 10)
        finish_process(receiver)
        if not address or reason != "timeout" or not port_closed(address):
            raise RuntimeError("Timeout did not close the loopback listener")
        print("PASS listener bound only 127.0.0.1, closed on timeout", flush=True)

        with ThreadingHTTPServer(("127.0.0.1", 0), PublicFixture) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            results = {}
            try:
                with public_origin(args.tunnel.resolve(), server, evidence) as origin:
                    names = WINDOWS_BROWSERS if WINDOWS else ("Safari", "Google Chrome")
                    for browser in names:
                        path, version = windows_browser(browser, evidence) if WINDOWS else mac_browser(browser)
                        if not path:
                            results[browser] = {"result": "unverified", "reason": "stable browser not installed"}
                        else:
                            results[browser] = {"version": version, "cases": []}
                            for mode in MODES:
                                try:
                                    case = run_case(evidence, listener, origin, browser, path, mode)
                                except (OSError, subprocess.SubprocessError, RuntimeError) as error:
                                    case = {"mode": mode, "result": "unverified", "reason": str(error)}
                                results[browser]["cases"].append(case)
                                print(browser, json.dumps(case), flush=True)
                        (evidence / "results.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
            finally:
                server.shutdown()
        required = ("Edge", "Chrome") if WINDOWS else ("Safari", "Google Chrome")
        if any(
            not results[name].get("cases") or any(case["result"] != "pass" for case in results[name]["cases"])
            for name in required
        ):
            raise SystemExit(1)
    finally:
        if not WINDOWS and "disabled" in (evidence / "firewall-default.txt").read_text().lower():
            subprocess.run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "off"], check=True)


if __name__ == "__main__":
    main()
