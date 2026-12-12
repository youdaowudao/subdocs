"""Run the candidate in an interactive Windows 10/11 Enterprise evaluation VM.

Only a disposable Actions Linux runner may provision it. Product checks run
inside Windows after interactive logon, never in Windows Server or Session 0.
"""
from pathlib import Path
import argparse
import platform
import runpy
import json
import os
import re
import shutil
import subprocess
import sys
import time

REPO = Path(__file__).resolve().parents[3]
IMAGE = 'dockurr/windows@sha256:16fd7c39a3e48bb946d29c59dc6015942e5b900a1fa5d7e5552053bfc48ee2ea'


def run(args, timeout=600, check=True):
    result = subprocess.run(args, text=True, capture_output=True, timeout=timeout)
    if check and result.returncode:
        # Installer URLs can carry temporary query credentials; never echo them.
        detail = re.sub(r'https?://[^\s]+', '[download URL]', result.stderr[-1200:])
        raise RuntimeError(f'{args[0]} exited {result.returncode}: {detail}')
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--version', choices=['10', '11'], default='10')
    parser.add_argument('--layout-only', action='store_true')
    parser.add_argument('--suite', default='chinese')
    parser.add_argument('--variant', default='')
    options = parser.parse_args()
    if platform.machine() != 'x86_64' or os.environ.get('RUNNER_ARCH') != 'X64' or os.environ.get('RUNNER_ENVIRONMENT') != 'github-hosted':
        raise SystemExit('A disposable hosted x64 runner is required.')
    if options.suite != 'chinese' and options.layout_only:
        parser.error('--layout-only belongs to the Chinese UI suite')
    version = options.version
    if os.environ.get('GITHUB_ACTIONS') != 'true' or os.environ.get('RUNNER_OS') != 'Linux':
        raise SystemExit('This provisioner only runs in an isolated GitHub Linux VM.')
    root = Path(os.environ['RUNNER_TEMP']) / ('chinese-win' + version)
    root.mkdir()
    report = root / 'shared/report'
    report.mkdir(parents=True)
    # Remove only preinstalled, unused SDKs in this disposable runner if the
    # Microsoft evaluation image otherwise cannot fit. Never run on the host.
    if shutil.disk_usage(root).free < 32 * 1024**3:
        cleanup = "import shutil; [shutil.rmtree(p, ignore_errors=True) for p in ['/usr/local/lib/android','/usr/share/dotnet','/opt/ghc','/opt/hostedtoolcache/CodeQL']]"
        run(['sudo', 'python3', '-c', cleanup])
    if shutil.disk_usage(root).free < 32 * 1024**3:
        raise RuntimeError(f'Windows {version} VM needs at least 32 GiB available; no UI checks ran.')
    if not Path('/dev/kvm').exists():
        raise RuntimeError('This runner has no KVM acceleration; no Windows UI checks ran.')
    oem = root / 'oem'
    shutil.copytree(Path(__file__).parent / 'win10-oem', oem)
    (oem / 'windows-version.txt').write_text(version)
    extra = {}
    if options.suite != 'chinese':
        prepare = runpy.run_path(str(REPO / 'tests/windows-x64/payload.py'))['prepare']
        extra = prepare(oem, root/'shared', options.suite, options.variant)
    if options.layout_only:
        (oem / 'layout-only.txt').touch()
    for name in ['tests/codex-chinese-desktop.ps1', 'docs/public/install/chinese.ps1',
                 'usegoodai-codex-installer/quick-connect/connect/testdata/expected-config.toml',
                 'usegoodai-codex-installer/quick-connect/connect/testdata/expected-auth.json',
                 'usegoodai-codex-installer/quick-connect/tools/windows_chinese_ui.ps1',
                 'usegoodai-codex-installer/quick-connect/tools/windows_desktop_ready.ps1']:
        target = oem / 'repo' / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(REPO / name, target)
    shutil.copyfile(REPO / 'docs/public/download/usegoodai-quick-connect-windows-x64.exe', oem / 'candidate.exe')
    run_with_retry(root, version, extra)


IDLE_SECONDS = 600


class NoProgress(TimeoutError):
    pass


class Progress:
    """Use actual milestones. Repeated log text or new screenshots do not count."""
    def __init__(self):
        self.seen = set()
        self.high_water = {}
        self.last = time.monotonic()
        self.step = 'Starting the guest'

    def observe(self, report, storage):
        milestones = []
        if not (report/'environment.json').is_file():
            # Before sign-in, only a new high-water mark on setup files
            # counts. Ignore small metadata writes, ISO cleanup and rewrites
            # of already allocated space. Linux st_blocks uses 512-byte units.
            for path in storage.iterdir():
                try:
                    if not path.is_file():
                        continue
                    allocated_mib = path.stat().st_blocks // 2048
                except FileNotFoundError:
                    continue
                if allocated_mib > self.high_water.get(path.name, 0):
                    self.high_water[path.name] = allocated_mib
                    milestones.append(f'Windows setup: {sum(self.high_water.values())} MiB allocated')
        else:
            milestones.append('Interactive Windows session')
        if (report/'desktop-readiness').is_dir():
            milestones.append('Desktop readiness completed')
        try:
            stage = (report/'stage.txt').read_text(encoding='utf-8-sig').strip()
            if stage:
                milestones.append(stage[-200:])
        except (OSError, UnicodeError):
            pass
        try:
            cases = json.loads((report/'report.json').read_text(encoding='utf-8-sig')).get('cases', [])
            if cases:
                milestones.append(f'{len(cases)} UI cases completed')
        except (OSError, ValueError):
            pass
        now = time.monotonic()
        for step in milestones:
            if step not in self.seen:
                self.seen.add(step)
                self.last, self.step = now, step
                print(step, flush=True)
        if now - self.last >= IDLE_SECONDS:
            raise NoProgress(f'No progress for {IDLE_SECONDS}s. Last step: {self.step}')
        return IDLE_SECONDS - (now - self.last)


def run_with_retry(root, version, extra):
    report = root/'shared/report'
    for attempt in (1, 2):
        try:
            run_guest(root, version, extra, attempt)
            return
        except NoProgress as error:
            (report/'timeout.txt').write_text(str(error))
            if (report/'failure.txt').is_file():
                raise RuntimeError('Guest already reported a failure before the stall. See failure.txt.') from error
            if attempt == 2:
                raise
            print(f'::warning::{error}. Retrying once with a fresh Windows guest.', flush=True)
            # The previous VM is gone. Keep its evidence separate, never
            # reuse the disk, completion.json, screenshots or progress.
            report.rename(root/'failed-first-attempt')
            report.mkdir()
            (root/'failed-first-attempt').rename(report/'failed-first-attempt')
            run(['sudo', 'python3', '-c', 'import shutil,sys; shutil.rmtree(sys.argv[1])', str(root/'storage')], timeout=60)


def run_guest(root, version, extra, attempt):
    report = root/'shared/report'
    oem = root/'oem'
    storage = root / 'storage'
    storage.mkdir()
    name = 'usegoodai-chinese-win' + version + '-' + os.environ['GITHUB_RUN_ID']
    (report / 'host.json').write_text(json.dumps({'attempt': attempt, 'image': IMAGE, 'hostArch': platform.machine(), **extra, 'commit': os.environ['GITHUB_SHA'], 'minimumFreeBytes': shutil.disk_usage(root).free}, indent=2))
    try:
        run(['docker', 'run', '-d', '--name', name, '--device=/dev/kvm', '--device=/dev/net/tun',
             '--cap-add=NET_ADMIN', '-p', '127.0.0.1:8006:8006', '-e', f'VERSION={version}e',
             '-e', 'LANGUAGE=Chinese', '-e', 'USERNAME=UseGoodAITest', '-e', 'RAM_SIZE=4G',
             '-e', 'CPU_CORES=2', '-e', 'DISK_SIZE=64G',
             '-v', f'{storage}:/storage', '-v', f'{oem}:/oem', '-v', f'{root / "shared"}:/shared', IMAGE], timeout=IDLE_SECONDS)
        progress = Progress()
        while True:
            completion = report / 'completion.json'
            if completion.exists():
                result = json.loads(completion.read_text(encoding='utf-8-sig'))
                if extra and result.get('passed'):
                    for key in ['suite', 'variant', 'sha', 'digest']:
                        if result.get(key) != extra[key]:
                            raise RuntimeError('Incomplete guest evidence: ' + key)
                environment = json.loads((report/'environment.json').read_text(encoding='utf-8-sig'))
                if (environment['architecture'] != 'AMD64' or environment['productType'] != 1
                        or not environment['session'] or ('Windows '+version) not in environment['caption']):
                    raise RuntimeError('Unexpected Windows desktop/CPU/session')
                if result.get('passed') is not True or (report/'failure.txt').exists():
                    raise RuntimeError(f'Windows {version} did not pass: ' + json.dumps(result, ensure_ascii=False))
                scope = report/'scope.txt'
                if scope.is_file():
                    print(f'Windows {version}: {scope.read_text(encoding="utf-8-sig").strip()}', flush=True)
                else:
                    print(f'Windows {version} {extra.get("suite", "chinese")} checks passed.', flush=True)
                return
            remaining = progress.observe(report, storage)
            state = run(['docker', 'inspect', '-f', '{{.State.Running}}', name], timeout=10, check=False).stdout.strip()
            if state != 'true':
                raise RuntimeError(f'Windows {version} VM stopped before producing a test result.')
            time.sleep(min(10, remaining))
    except subprocess.TimeoutExpired as error:
        if error.cmd[:2] == ['docker', 'run']:
            raise NoProgress(f'No progress for {IDLE_SECONDS}s. Last step: starting Windows VM') from error
        raise
    finally:
        try:
            logs = run(['docker', 'logs', name], timeout=10, check=False)
            sanitized = re.sub(r'https?://[^\s]+', '[download URL]', logs.stdout + logs.stderr)
            (report / 'vm.log').write_text(sanitized)
        finally:
            run(['docker', 'rm', '-f', name], timeout=30, check=False)


if __name__ == '__main__':
    main()
