#!/usr/bin/env python3
"""Build both native assistants and their website downloads.

On Apple silicon: python3 build.py --mac-only
For cross-packaging: python3 build.py --mac-launcher PATH
"""

import argparse
import importlib.util
import shutil
import sys
from pathlib import Path

from packaging import WORK_ROOT, mac_application, write_checksums, zip_application

PROJECT_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_ROOT = PROJECT_ROOT / "dist" / "desktop"
WINDOWS = OUTPUT_ROOT / "Windows-x64"
MAC = OUTPUT_ROOT / "Mac-Apple芯片"
DOWNLOAD = OUTPUT_ROOT / "download"

ASSISTANT = "UseGoodAI中转快速接入助手"
ASSISTANT_TOOL = "1." + ASSISTANT
# Preserve the existing usegoodai:// handler identity.
ASSISTANT_IDENTIFIER = "com.usegoodai.codex-config"
ASSISTANT_VERSION = "1.2.0"
WINDOWS_DOWNLOAD = "usegoodai-quick-connect-windows-x64.exe"
MAC_DOWNLOAD = "usegoodai-quick-connect-mac-arm64.zip"

def load_quick_connect():
    spec = importlib.util.spec_from_file_location("quick_connect_build", PROJECT_ROOT / "quick-connect" / "build.py")
    module = importlib.util.module_from_spec(spec)
    previous = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        spec.loader.exec_module(module)
    finally:
        sys.dont_write_bytecode = previous
    return module


# Registers usegoodai:// links with Launch Services when the .app is first seen.
URL_TYPES = {"CFBundleURLTypes": [{
    "CFBundleURLName": "com.usegoodai.import",
    "CFBundleURLSchemes": ["usegoodai"],
}]}


def assistant_mac(output: Path, launcher: Path) -> Path:
    files = {}
    for name in ("codex-models.sh", "antigravity.sh"):
        data = (PROJECT_ROOT / "install" / name).read_bytes()
        if data != (PROJECT_ROOT.parent / "docs/public/install" / name).read_bytes():
            raise SystemExit(f"Mac {name} 与站点副本不一致。")
        files[name] = data
    return mac_application(output, ASSISTANT_IDENTIFIER, ASSISTANT_VERSION,
                           files, runner=None, launcher=launcher, extra_info=URL_TYPES)


def check_mac_launcher(path: Path) -> Path:
    header = path.read_bytes()[:8]
    if header != bytes.fromhex("cffaedfe0c000001"):
        raise SystemExit(f"{path} 不是 Apple 芯片 Mac 程序。")
    return path


def main() -> None:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--mac-only", action="store_true", help="在 Mac 上只构建 Mac 版快速接入助手")
    group.add_argument("--mac-launcher", type=Path, help="Actions 构建好的 Mac 启动器（.app 内 Contents/MacOS/launcher）")
    options = parser.parse_args()

    quick_connect = load_quick_connect()
    if f'MacVersion  = "{ASSISTANT_VERSION}"' not in (PROJECT_ROOT / "quick-connect/connect/product.go").read_text():
        raise SystemExit("Mac 版本号与 quick-connect/connect/product.go 不一致。")
    if options.mac_launcher:
        # Copied aside first: the given file may sit inside OUTPUT_ROOT.
        mac_launcher = WORK_ROOT / "mac-launcher"
        mac_launcher.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(check_mac_launcher(options.mac_launcher.resolve()), mac_launcher)
    elif sys.platform == "darwin":
        mac_launcher = None
    else:
        raise SystemExit("Mac 版快速接入助手只能在 Mac 上编译：请手动触发 GitHub Actions 的 mac-quick-connect 打包，"
                         "再用 --mac-launcher 指定下载产物里的 Contents/MacOS/launcher。")
    # Start clean so replaced tools, such as 1.Codex接入配置, do not linger.
    shutil.rmtree(OUTPUT_ROOT, ignore_errors=True)
    if mac_launcher is None:
        mac_launcher = check_mac_launcher(quick_connect.build_mac(OUTPUT_ROOT / ".mac-launcher" / "launcher"))

    assistant_mac(MAC / f"{ASSISTANT_TOOL}.app", mac_launcher)
    # Website download: fixed English name; the site's headers give the
    # Chinese file name. The Mac .app in the zip has no tool number.
    staging = OUTPUT_ROOT / ".download-staging"
    zip_application(assistant_mac(staging / f"{ASSISTANT}.app", mac_launcher), DOWNLOAD / MAC_DOWNLOAD)
    shutil.rmtree(staging)
    shutil.rmtree(OUTPUT_ROOT / ".mac-launcher", ignore_errors=True)
    if options.mac_only:
        write_checksums(OUTPUT_ROOT)
        print(OUTPUT_ROOT)
        return

    quick_connect.build_windows(WINDOWS / f"{ASSISTANT_TOOL}.exe")
    shutil.copyfile(WINDOWS / f"{ASSISTANT_TOOL}.exe", DOWNLOAD / WINDOWS_DOWNLOAD)
    windows_download = DOWNLOAD / WINDOWS_DOWNLOAD
    quick_connect.write_windows_release_manifest(windows_download, windows_download.with_suffix(".json"))

    write_checksums(OUTPUT_ROOT)
    print(OUTPUT_ROOT)


if __name__ == "__main__":
    main()
