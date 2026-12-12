#!/usr/bin/env python3
"""Check a quarantined, signed download on a disposable macOS desktop.

An observed Gatekeeper block is a distribution test, never a successful launch.
Keep the actual start, visibility and button tests in the signed picker suite.
"""
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import time
import uuid

WORK = Path(os.environ.get('RUNNER_TEMP', '/tmp')) / 'mac-app-open'
REPORT = WORK / 'report'
TOOLS = Path(__file__).parent / 'auto-connect'


def run(args, timeout=60, required=True):
    result = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    if required and result.returncode:
        raise RuntimeError(f'{args[0]} failed ({result.returncode}): {result.stderr[-240:]}')
    return {'code': result.returncode, 'out': (result.stdout + result.stderr).strip()[-2500:]}


def mark(path, recursive=False):
    flag = f'0083;{int(time.time()):x};Safari;{str(uuid.uuid4()).upper()}'
    run(['xattr', '-rw' if recursive else '-w', 'com.apple.quarantine', flag, str(path)])
    if run(['xattr', '-p', 'com.apple.quarantine', str(path)])['out'] != flag:
        raise RuntimeError('Missing quarantine attribute')


def observe(label, action, info):
    result = run([str(WORK / 'screen'), str(REPORT / (label + '.png')), action], required=False)
    info['screens'][label] = result
    print(label, result['out'][:380], flush=True)
    if result['code'] == 20:
        raise RuntimeError('Damaged application prompt on visible desktop')
    if result['code'] not in (0, 10):
        raise RuntimeError('Failed to capture and classify visible screen')
    return result['code'] == 0


def inspect(archive, index, info):
    source = WORK / f'download-{index}.zip'
    source.write_bytes(archive.read_bytes())
    info.update(sha256=hashlib.sha256(source.read_bytes()).hexdigest(), screens={},
                actual_first_launch='unverified', quarantine_check='failed')
    mark(source)
    folder = WORK / f'extract-{index}'
    run(['ditto', '-x', '-k', str(source), str(folder)])
    apps = [p for p in folder.rglob('*.app') if not any(q.suffix == '.app' for q in p.parents)]
    if len(apps) != 1 or not apps[0].stem.endswith('UseGoodAI中转快速接入助手'):
        raise RuntimeError('Expected exactly the unified assistant')
    app = apps[0]
    mark(app, recursive=True)
    info['codesign'] = run(['codesign', '--verify', '--deep', '--strict', '-vv', str(app)])
    info['identity'] = run(['codesign', '-dvv', str(app)])
    info['spctl'] = run(['spctl', '--assess', '--type', 'execute', '-vv', str(app)], required=False)
    # open blocks until the user dismisses the system alert. Dismissing it
    # by killing CoreServicesUIAgent left the alert onscreen in earlier runs.
    opened = subprocess.Popen(['/usr/bin/open', str(app)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for attempt in range(9):
            time.sleep(2)
            if not observe(f'{index}-first-{attempt}', 'dismiss', info):
                continue
            # Gatekeeper moves its alert during the entrance animation.
            # A hit on the old position is not an observed dismissal.
            time.sleep(2)
            if observe(f'{index}-dismissed-{attempt}', 'after', info):
                break
        else:
            raise RuntimeError('Gatekeeper alert or actual dismissal not proven')
    finally:
        try:
            opened.wait(timeout=3)
        except subprocess.TimeoutExpired:
            opened.terminate()
            opened.wait(timeout=5)
    run(['open', 'x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension'])
    time.sleep(5)
    for attempt in range(7):
        if observe(f'{index}-settings-{attempt}', 'settings', info):
            break
        observe(f'{index}-scroll-{attempt}', 'scroll', info)
        time.sleep(1)
    else:
        raise RuntimeError('Open Anyway not visibly associated with this application')
    time.sleep(3)
    if observe(f'{index}-confirm', 'confirm', info):
        time.sleep(3)
    if observe(f'{index}-auth', 'auth', info):
        info['admin_prompt'] = 'visible, no password entered'
        print('::warning::Gatekeeper challenge verified. Administrator password required. First launch after approval UNVERIFIED.')
    else:
        # No administrative prompt is not evidence of a successful launch.
        screen = REPORT / f'{index}-window.png'
        info['foreground'] = run([str(WORK / 'window'), str(app), str(screen), '一键接入.*Antigravity'])
        info['actual_first_launch'] = 'foreground picker observed'
    info['quarantine_check'] = 'expected prompt and Open Anyway verified'
    if summary := os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(summary, 'a', encoding='utf-8') as out:
            print(f"### {archive.name} 的隔离下载检查", file=out)
            print("已核对整体签名、首次拦截和系统设置中的「仍要打开」。", file=out)
            if info.get('admin_prompt'):
                print("\n**放行后首次启动未验证。** 系统认证窗口在前台，等待管理员密码。"
                      "本项到此结束，普通解压副本的窗口验收单独记录。", file=out)
            else:
                print("\n已在前台识别助手的接入小窗。", file=out)
            print(f"\nSHA-256 `{info['sha256']}`", file=out)
    print(json.dumps({k: info[k] for k in ('sha256', 'quarantine_check', 'actual_first_launch')}), flush=True)


def main():
    if os.environ.get('GITHUB_ACTIONS') != 'true' or platform.system() != 'Darwin' or platform.machine() != 'arm64':
        raise SystemExit('Disposable Apple Silicon runner only')
    if len(sys.argv) != 2:
        raise SystemExit('Use one fresh graphical session per archive')
    REPORT.mkdir(parents=True, exist_ok=True)
    run(['swiftc', str(TOOLS / 'mac-security.swift'), '-o', str(WORK / 'screen')], timeout=180)
    run(['swiftc', str(TOOLS / 'mac-window.swift'), '-o', str(WORK / 'window')], timeout=180)
    archive = Path(sys.argv[1])
    result = {'system': run(['sw_vers'])['out'], 'archive': archive.name}
    try:
        inspect(archive, 0, result)
    finally:
        (REPORT / 'report.json').write_text(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
