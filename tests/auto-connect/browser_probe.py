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
import urllib.request
import time
from pathlib import Path
from urllib.parse import urlsplit


WINDOWS = platform.system() == "Windows"
MODES = ("full", "partial")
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
    # The vendor may still hold the installer open after the browser is ready.
    # A locked file is reclaimed with the disposable Actions runner.
    with tempfile.TemporaryDirectory(prefix="loopback-360-", ignore_cleanup_errors=True) as temporary:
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

            download = [
                "curl.exe", "--fail", "--silent", "--show-error", "--location", "--connect-timeout", "20",
                "--max-time", "360", "--output", str(installer), f"https://down.360safe.com/se/{SE_INSTALLER}",
            ]
            if not attempt(download, 375):
                attempted_resume = installer.is_file() and installer.stat().st_size > 0
                retry = [*download, "--continue-at", "-"] if attempted_resume else download
                if not attempt(retry, 375) and attempted_resume:
                    installer.unlink(missing_ok=True)
                    attempt(download, 375)
            if not installer.is_file() or not installer.stat().st_size:
                # Schannel can fail when the hosted runner cannot contact
                # the revocation service. Retry with Python's verified TLS
                # stack and still require the pinned WinGet SHA-256 below.
                try:
                    with urllib.request.urlopen(download[-1], timeout=60) as response, installer.open("wb") as out:
                        shutil.copyfileobj(response, out)
                except OSError as error:
                    output.write(f"Verified HTTPS download failed: {error}\n")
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
                    output.write(f"Found installed browser at {path}\n")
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


def run_receiver(listener, directory, site, mode):
    args = ["-test.run=^TestBrowserProbe$", "-browser-probe", str(directory), "-browser-site", site, "-browser-case", mode]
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
    if parsed.scheme != "https" or not re.fullmatch(r"[a-f0-9]+\.subdocs\.pages\.dev", parsed.netloc) or parsed.path:
        raise RuntimeError("Expected a commit preview")
    for path in ("auto-connect", "website.mjs", "fixture.mjs"):
        raw = subprocess.run(
            ["curl.exe" if WINDOWS else "curl", "--fail", "--silent", "--show-error", "--max-time", "12", origin + PROBE_PATH + "/" + path],
            capture_output=True, check=True, timeout=15,
        ).stdout
        expected = Path(__file__).with_name(path if path.endswith(".mjs") else "auto-connect.html")
        if raw.replace(b"\r\n", b"\n") != expected.read_bytes().replace(b"\r\n", b"\n"):
            raise RuntimeError("Preview bytes did not match the synthetic site")


def visible_acknowledgement(file, browser):
    # Callback and a saved PNG are insufficient. Verify the actual foreground
    # process and the visible success icon, light panel and message on the
    # desktop. A welcome tab or floating installer cannot count as a pass.
    if WINDOWS:
        check = r"""
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Drawing;
using System.Runtime.InteropServices;
public class SeenResult {
 [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out uint pid);
 public static uint Foreground() {uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p);return p;}
 public static bool Visible(string path) {
  int panel=0,icon=0,words=0;
  int x1=int.MaxValue,x2=0,y1=int.MaxValue,y2=0;
  using(var b=new Bitmap(path)) {
   for(int y=60;y<b.Height-15;y++)for(int x=0;x<b.Width;x++){
    Color c=b.GetPixel(x,y);
    if (Math.Abs(c.R-233)<=2 && Math.Abs(c.G-249)<=2 && Math.Abs(c.B-243)<=2){
     panel++;x1=Math.Min(x1,x);x2=Math.Max(x2,x);y1=Math.Min(y1,y);y2=Math.Max(y2,y);
    }
   }
   if(panel<12000 || x2-x1<239 || y2-y1<44) return false;
   for(int y=y1;y<=y2;y++)for(int x=x1;x<=x2;x++){
    Color c=b.GetPixel(x,y);
    if(Math.Abs(c.R-15)<=2 && Math.Abs(c.G-118)<=2 && Math.Abs(c.B-110)<=2) icon++;
    if(Math.Abs(c.R-7)<=3 && Math.Abs(c.G-95)<=3 && Math.Abs(c.B-82)<=3) words++;
   }
  }
  Console.WriteLine("panel={0},icon={1},text={2}",panel,icon,words);
  return icon>300 && words>50;
 }
}
'@ -ReferencedAssemblies System.Drawing
$top = (Get-Process -Id ([SeenResult]::Foreground())).ProcessName
Write-Output "Foreground=$top"
if ($top -ne $env:EXPECTED_BROWSER -or ![SeenResult]::Visible($env:PROBE_SCREENSHOT)) { exit 1 }
"""
        exe = Path(WINDOWS_BROWSERS[browser][0]).stem
        return powershell(check, env={**os.environ, "PROBE_SCREENSHOT":str(file), "EXPECTED_BROWSER":exe},timeout=30).returncode == 0
    ocr = subprocess.run(["xcrun", "swift", str(Path(__file__).with_name("screen_text.swift")), str(file)],
                         capture_output=True, text=True, timeout=60, check=True).stdout
    foreground = subprocess.run(["osascript", "-l", "JavaScript", "-e",
        'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.frontmostApplication.localizedName.js'],
        capture_output=True, text=True, timeout=10, check=True).stdout.strip()
    print("Foreground", foreground, ocr.strip(), flush=True)
    return foreground == browser and "交给助手" in ocr.replace(" ", "") and "返回查看" in ocr.replace(" ", "")


def run_case(evidence, listener, origin, browser, path, mode):
    directory = evidence / f"{browser.replace(' ', '-')}-{mode}"
    directory.mkdir()
    profile = tempfile.TemporaryDirectory(prefix="loopback-browser-", ignore_cleanup_errors=True)
    receiver = run_receiver(listener, directory, origin + PROBE_PATH, mode)
    browser_process = None
    result = {"mode": mode}
    try:
        address = wait_for_path(directory / "address", 10)
        if not address or not address.startswith("127.0.0.1:"):
            raise RuntimeError("Receiver did not bind IPv4 loopback")
        url = wait_for_path(directory / "start", 5)
        if not url or not url.startswith("http://" + address + "/start/"):
            raise RuntimeError("No local start URL")
        browser_process = navigate(browser, path, Path(profile.name), url)
        screenshots = []
        for delay in (2, 4, 6):
            time.sleep(delay)
            filename = directory / f"desktop-{len(screenshots) + 1}.png"
            try:
                screenshots.append(capture(filename))
            except (OSError, subprocess.TimeoutExpired):
                screenshots.append(False)
        # WSL's optional installation prompt sometimes arrives long after
        # desktop readiness. Save the obscured frame, dismiss only an identified
        # system prompt and require a new, unobstructed capture of the result.
        if WINDOWS:
            check = r"""
$ErrorActionPreference='Stop'
. ./usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1 -Evidence $env:CASE_PATH -Library
$fg = Describe ([DesktopReadyNative]::GetForegroundWindow())
if ($fg.name -in @('wsl','WindowsTerminal','OpenConsole','SystemPropertiesPerformance') -and $fg.name -ne $env:EXPECTED_BROWSER) {
  Complete-Transient @{foreground=$fg}
  exit 12
}
"""
            retry = powershell(check, env={**os.environ, "CASE_PATH": str(directory),
                "EXPECTED_BROWSER":Path(WINDOWS_BROWSERS[browser][0]).stem}, timeout=90)
            if retry.returncode == 12:
                filename = directory / "desktop-after-prompt.png"
                screenshots.append(capture(filename))
        closed = wait_for_path(directory / "closed", 28)
        result.update(
            preview_url=origin + PROBE_PATH + "/auto-connect",
            callback_received=(directory / "received").is_file(),
            listener_exit=closed,
            port_closed=port_closed(address),
            screenshots=screenshots,
            result_visible=all(screenshots) and visible_acknowledgement(filename, browser),
        )
        result["result"] = (
            "pass" if result["callback_received"] and closed == "callback" and result["port_closed"] and result["result_visible"] else "fail"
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
    mac_firewall_was_off = not WINDOWS and "(State = 0)" in (evidence / "firewall-default.txt").read_text()
    if mac_firewall_was_off:
        subprocess.run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "on"], check=True)
    firewall_state(evidence / "firewall-test.txt")
    try:
        timeout_case = evidence / "listener-timeout"
        timeout_case.mkdir()
        receiver = run_receiver(listener, timeout_case, args.preview.rstrip("/") + PROBE_PATH, "timeout")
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
                print(browser, json.dumps(results[browser]), flush=True)
            else:
                results[browser] = {"version": version, "cases": []}
                print(f"{browser} version {version}", flush=True)
                if browser in ("360", "QQ"):
                    # Record the post-install first launch separately. Its
                    # vendor prompts can block navigation in a new browser.
                    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as fresh:
                        first = navigate(browser, path, Path(fresh), "about:blank")
                        try:
                            time.sleep(15)
                            capture(evidence / (browser+"-installer-welcome.png"))
                        finally:
                            finish_process(first)
                            time.sleep(2)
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
        if mac_firewall_was_off:
            subprocess.run(["sudo", "/usr/libexec/ApplicationFirewall/socketfilterfw", "--setglobalstate", "off"], check=True)
            firewall_state(evidence / "firewall-restored.txt")


if __name__ == "__main__":
    main()
