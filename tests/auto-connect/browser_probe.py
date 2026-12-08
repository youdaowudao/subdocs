import argparse
import hashlib
import json
import os
import platform
import plistlib
import re
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path
from urllib.parse import urlsplit


WINDOWS = platform.system() == "Windows"
MODES = ("302", "script")
REDIRECT_PORT = 43926
PROBE_PATH = "/_auto-connect"
WINDOWS_BROWSERS = {
    "Edge": ("Microsoft/Edge/Application/msedge.exe", "Microsoft.Edge"),
    "Chrome": ("Google/Chrome/Application/chrome.exe", "Google.Chrome"),
    "360": ("360/360se6/Application/360se.exe", "360.360SE"),
    "QQ": ("Tencent/QQBrowser/QQBrowser.exe", "Tencent.QQBrowser"),
}
SE_VERSION = "16.1.2000.64"
SE_INSTALLER = f"360se{SE_VERSION}.exe"
SE_SHA256 = "045d2695ee7621a5f7fb93891b556ba7ed16ac5bf5df0d5cd3c19787476cb852"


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
    if name == "360" and os.environ.get("APPDATA"):
        roaming = Path(os.environ["APPDATA"], "360se6/Application/360se.exe")
        if roaming.is_file():
            return roaming
    return None


def install_360(evidence):
    winget = shutil.which("winget")
    with tempfile.TemporaryDirectory(prefix="loopback-360-") as temporary:
        directory = Path(temporary)
        installer = directory / SE_INSTALLER
        with (evidence / "install-360.log").open("w", encoding="utf-8") as output:
            def attempt(command, timeout):
                output.write("\n" + subprocess.list2cmdline(command) + "\n")
                output.flush()
                try:
                    return subprocess.run(command, stdout=output, stderr=subprocess.STDOUT, timeout=timeout).returncode == 0
                except (OSError, subprocess.TimeoutExpired) as error:
                    output.write(f"{error}\n")
                    return False

            attempt(
                ["curl.exe", "--fail", "--silent", "--show-error", "--location", "--connect-timeout", "10",
                 "--max-time", "75", "--output", str(installer), f"https://down.360safe.com/se/{SE_INSTALLER}"],
                80,
            )
            for number, mirror in enumerate((
                "https://mirror.nju.edu.cn/winget-source",
                "https://mirrors.ustc.edu.cn/winget-source",
                "https://mirrors.zju.edu.cn/winget-source",
            )):
                if installer.is_file() and installer.stat().st_size != 0:
                    with installer.open("rb") as file:
                        if hashlib.file_digest(file, "sha256").hexdigest() == SE_SHA256:
                            break
                    installer.unlink()
                if not winget:
                    break
                name = f"auto-connect-360-{number}"
                try:
                    if attempt([winget, "source", "add", "--name", name, "--arg", mirror,
                                "--accept-source-agreements", "--disable-interactivity"], 28):
                        attempt([winget, "download", "--id", "360.360SE", "--exact", "--version", SE_VERSION,
                                 "--architecture", "x64", "--source", name, "--download-directory", str(directory),
                                 "--accept-source-agreements", "--accept-package-agreements", "--disable-interactivity"], 75)
                        for downloaded in directory.glob("*.exe"):
                            with downloaded.open("rb") as file:
                                matched = hashlib.file_digest(file, "sha256").hexdigest() == SE_SHA256
                            if matched:
                                if downloaded != installer:
                                    downloaded.replace(installer)
                                break
                finally:
                    attempt([winget, "source", "remove", "--name", name, "--disable-interactivity"], 12)
            if not installer.is_file():
                output.write("No 360 installer could be downloaded.\n")
                return None
            with installer.open("rb") as file:
                if hashlib.file_digest(file, "sha256").hexdigest() != SE_SHA256:
                    output.write("The installer did not match the official WinGet manifest SHA-256.\n")
                    return None
            output.write(f"Verified 360 installer SHA-256 {SE_SHA256}\n")
            install_path = Path(os.environ["RUNNER_TEMP"], "360-installed")
            attempt([str(installer), "--silent-install", f"--install-path={install_path}"], 60)
            end = time.monotonic() + 20
            while time.monotonic() < end:
                path = find_windows_browser("360") or next(install_path.rglob("360se.exe"), None)
                if path is not None:
                    return path
                time.sleep(1)
            output.write("The verified installer did not leave a runnable 360se.exe.\n")
            # The vendor documents extracting chrome.7z from the offline installer.
            seven_zip = shutil.which("7z") or str(Path(os.environ["ProgramFiles"], "7-Zip/7z.exe"))
            if Path(seven_zip).is_file() and attempt(
                [seven_zip, "x", "-y", f"-o{directory / 'unpacked'}", str(installer)], 55
            ):
                chrome = next((directory / "unpacked").rglob("chrome.7z"), None)
                if chrome and attempt([seven_zip, "x", "-y", f"-o{install_path}", str(chrome)], 70):
                    output.write("Using the unpacked official browser executable.\n")
                    return next(install_path.rglob("360se.exe"), None)
    return None


def windows_browser(name, evidence):
    path = find_windows_browser(name)
    if not path and name == "360":
        path = install_360(evidence)
    if not path and name in ("Chrome", "QQ") and shutil.which("winget"):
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


def run_receiver(listener, directory, timeout, port=0):
    args = [str(directory), timeout, str(port)]
    if WINDOWS:
        return subprocess.Popen([str(listener), *args])
    subprocess.run(["open", "-n", "-a", str(listener), "--args", *args], check=True, timeout=12)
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


def check_preview(origin, evidence):
    parsed = urlsplit(origin)
    if parsed.scheme != "https" or not re.fullmatch(r"[a-f0-9]+\.subdocs\.pages\.dev", parsed.netloc):
        raise RuntimeError("Expected an immutable HTTPS Cloudflare Pages deployment URL")
    curl = "curl.exe" if WINDOWS else "/usr/bin/curl"
    redirect = subprocess.run(
        [curl, "--silent", "--show-error", "--max-time", "12", "--dump-header", "-", "--output",
         "NUL" if WINDOWS else "/dev/null", origin + PROBE_PATH + "/redirect"],
        check=True, capture_output=True, text=True,
    ).stdout
    (evidence / "public-302.txt").write_text(redirect, encoding="utf-8")
    location = f"http://127.0.0.1:{REDIRECT_PORT}/callback?code=synthetic-code&state=synthetic-state"
    if not re.search(r"(?im)^HTTP/\S+ 302\b", redirect) or f"location: {location}" not in redirect.lower():
        raise RuntimeError("The deployed preview did not serve the expected HTTP 302")
    page = subprocess.run(
        [curl, "--fail", "--silent", "--show-error", "--location", "--max-time", "12",
         origin + PROBE_PATH + "/script.html"],
        check=True, capture_output=True, text=True,
    ).stdout
    if "Public HTTPS loopback test" not in page or "location.assign" not in page:
        raise RuntimeError("The deployed preview did not serve the script fixture")
    (evidence / "public-script.html").write_text(page, encoding="utf-8")


def run_case(evidence, listener, origin, browser, path, mode):
    directory = evidence / f"{browser.replace(' ', '-')}-{mode}"
    directory.mkdir()
    profile = tempfile.TemporaryDirectory(prefix="loopback-browser-", ignore_cleanup_errors=True)
    receiver = run_receiver(listener, directory, "35s", REDIRECT_PORT if mode == "302" else 0)
    browser_process = None
    result = {"mode": mode}
    try:
        address = wait_for_path(directory / "address", 10)
        if not address or not address.startswith("127.0.0.1:"):
            raise RuntimeError("Receiver did not bind IPv4 loopback")
        port = address.rsplit(":", 1)[1]
        fixture_path = "/redirect" if mode == "302" else "/script.html?port=" + port
        browser_process = navigate(browser, path, Path(profile.name), origin + PROBE_PATH + fixture_path)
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
            preview_url=origin + PROBE_PATH + fixture_path,
            callback_received=(directory / "received").is_file(),
            listener_exit=closed,
            port_closed=port_closed(address),
            screenshots=screenshots,
        )
        result["result"] = (
            "pass" if result["callback_received"] and closed == "callback" and result["port_closed"] else "fail"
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
    parser.add_argument("--preview", required=True)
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
        receiver = run_receiver(listener, timeout_case, "8s")
        address = wait_for_path(timeout_case / "address", 10)
        if address:
            try:
                capture(timeout_case / "while-listening.png")
            except (OSError, subprocess.TimeoutExpired):
                pass
        reason = wait_for_path(timeout_case / "closed", 10)
        finish_process(receiver)
        if not address or reason != "timeout" or not port_closed(address):
            raise RuntimeError("Timeout did not close the loopback listener")
        print("PASS listener bound only 127.0.0.1, closed on timeout", flush=True)

        origin = args.preview.rstrip("/")
        check_preview(origin, evidence)
        results = {}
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
        if any(
            not results[name].get("cases") or any(case["result"] != "pass" for case in results[name]["cases"])
            for name in names
        ):
            raise SystemExit(1)
    finally:
        if not WINDOWS and "disabled" in (evidence / "firewall-default.txt").read_text().lower():
            subprocess.run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "off"], check=True)


if __name__ == "__main__":
    main()
