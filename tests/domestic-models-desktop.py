"""Run only on a fresh hosted runner. Exercise the shipped import and the real desktop picker."""
import json
import os
from pathlib import Path
import platform
import re
import runpy
import shutil
import socket
import subprocess
import sys
import time
import tomllib
import uuid
import zipfile

assert os.environ.get('GITHUB_ACTIONS') == 'true' and os.environ.get('RUNNER_ENVIRONMENT') == 'github-hosted'
win = os.name == 'nt'
assert win or sys.platform == 'darwin'
repo = Path(__file__).resolve().parents[1]
if win:
    checkpoint = runpy.run_path(str(repo/'tests/windows-x64/checkpoint.py'))['checkpoint']
driver = runpy.run_path(str(repo / 'tests/video-media-desktop-v0109.py'))
support, run, evaluate, cdp = (driver[k] for k in ('support', 'run', 'evaluate', 'cdp'))
tools = repo / 'usegoodai-codex-installer/quick-connect/tools'
temp = Path(os.environ['RUNNER_TEMP'])
report, work = temp / 'domestic-desktop', temp / 'domestic-work'
report.mkdir(exist_ok=True)
work.mkdir()
home = Path.home() / '.codex'
assert not any((home / name).exists() for name in ('auth.json', 'config.toml', 'sessions'))
home.mkdir(exist_ok=True)
bundle = repo / 'docs/public/download/usegoodai-tools.zip'
target = 'gpt-6.3-astra'
marker = 'Astra-' + uuid.uuid4().hex[:10]
state = dict(sha=os.environ['GITHUB_SHA'], system=platform.platform(), cpu=platform.machine(),
             bundle=support['digest'](bundle), requests=[], marker=marker)


def record(stage, **values):
    if stage != 'failed':
        state.pop('last', None)
    state.update(stage=stage, **values)
    (report / 'report.json').write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding='utf-8')
    if win:
        checkpoint('Codex desktop '+stage, report)
    print(stage, flush=True)


def wait(check, timeout=40):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            value = check()
            if value:
                return value
        except (OSError, IndexError, ValueError, StopIteration) as exc:
            state['last'] = str(exc)[:180]
        time.sleep(1)
    raise TimeoutError(state['stage'])


worker = None


def native_reply(field):
    for line in worker.stdout:
        if line.startswith('{'):
            reply = json.loads(line)
            if reply.get(field):
                return reply
    raise RuntimeError('Windows input helper exited before confirming the operation')


def native(mode, name, point=None):
    global worker
    # A new PowerShell process between clicks can interrupt open menus.
    if worker is None:
        worker = subprocess.Popen(
            ['powershell', '-NoProfile', '-STA', '-File', str(repo/'tests/windows-codex-input.ps1'),
             '-Evidence', str(report), '-ExpectedExecutable', str(exe), '-Serve'],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding='utf-8',
            creationflags=subprocess.CREATE_NO_WINDOW)
        native_reply('codex_input_ready')
    request = dict(mode=mode, name=name)
    if point:
        width, height = evaluate('JSON.stringify([innerWidth,innerHeight])')
        request.update(x=point['x']/width, y=point['y']/height)
    if mode == 'text':
        request['text_file'] = str(work/'prompt.txt')
    worker.stdin.write(json.dumps(request) + '\n')
    worker.stdin.flush()
    reply = native_reply('codex_input_result')
    if reply.get('name') != name or not reply['ok']:
        raise RuntimeError(str(reply))


def restore_from_taskbar():
    # After a second MSIX launch the runner console can cover the entire
    # title bar. Click the unique visible taskbar entry, then use the usual
    # foreground and executable checks before interacting with the client.
    run(['powershell', '-NoProfile', '-Command', r"""
        . $env:DESKTOP_HELPER -Evidence $env:REPORT -Library
        $fg = Describe ([DesktopReadyNative]::GetForegroundWindow())
        if ((Get-Process -Id $fg.pid -ErrorAction SilentlyContinue).Path -eq $env:OFFICIAL_EXE) { return }
        $tray = $root.FindAll($scope,$all) | Where-Object { $_.Current.ClassName -eq 'Shell_TrayWnd' } | Select-Object -First 1
        if (!$tray) { return }
        $entry = @($tray.FindAll($desc,$all) | Where-Object {
            !$_.Current.IsOffscreen -and $_.Current.Name -match '^(ChatGPT|Codex)\b' -and
            $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button
        })
        if ($entry.Count -ne 1) { return }
        $r = $entry[0].Current.BoundingRectangle
        $x = [int]($r.X+$r.Width/2); $y = [int]($r.Y+$r.Height/2)
        $hit = Owner-Root ([DesktopReadyNative]::WindowFromPoint((New-Object DesktopReadyNative+Point($x,$y))))
        if ($hit.ToInt64() -eq $tray.Current.NativeWindowHandle) {
            Capture 'before-taskbar'
            [DesktopReadyNative]::Click($x,$y)
        }
    """], env={**os.environ, 'OFFICIAL_EXE': str(exe), 'REPORT': str(report),
                'DESKTOP_HELPER': str(tools/'windows_desktop_ready.ps1')})


def dismiss_python_prompt():
    # On macOS 15 the *test runner* can request access to the LAN.
    # This fixture needs loopback only. Refuse just the identified dialog
    # and repeat the normal foreground and pixel checks afterwards.
    if state.get("python_prompt"):
        return
    result = subprocess.run([str(work/'check-system'), str(report/'network-prompt.png'), 'python'],
                            text=True, capture_output=True, timeout=25)
    (report/'network-prompt.txt').write_text(result.stdout+result.stderr)
    if result.returncode == 0:
        state["python_prompt"] = "denied"
    elif result.returncode != 10:
        raise RuntimeError("Unexpected system dialog")


def mac_input(name, action=()):
    # CDP only locates the control. The desktop must be visible before
    # actual mouse/key input or the report cannot be marked successful.
    def act():
        result=subprocess.run([str(work/'check-window'),str(exe),str(report/(name+'.png')),
            r'[\p{L}\d]',*action],text=True,capture_output=True,timeout=40)
        (report/(name+'.txt')).write_text(result.stdout+result.stderr)
        if result.returncode and ('wrongApp' in result.stdout or 'covered' in result.stdout):
            dismiss_python_prompt()
        return result.returncode==0
    wait(act,25)


def capture(name):
    if win:
        native('capture', name)
    else:
        mac_input(name)


def click(point, name):
    if win:
        native('click', name, point)
    else:
        scale,bar=evaluate('JSON.stringify([outerWidth/innerWidth,outerHeight-innerHeight*(outerWidth/innerWidth)])')
        mac_input(name,('click',str(scale*point['x']),str(scale*point['y']+bar)))
    time.sleep(1)


def find(pattern, selector='button'):
    rows = evaluate('''JSON.stringify([...document.querySelectorAll(%s)].filter(e=>{
        const r=e.getBoundingClientRect(),hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
        return !e.disabled && r.width && r.height && hit && e.contains(hit)
    }).map(e=>{const r=e.getBoundingClientRect();return {text:(e.innerText||e.getAttribute("aria-label")||"").trim(),
        x:r.left+r.width/2,y:r.top+r.height/2,area:r.width*r.height}}))''' % json.dumps(selector))
    return min((r for r in rows if re.search(pattern, r['text'], re.I)), key=lambda r:r['area'], default=None)


class Model(support['StandInModel']):
    def next_item(self, request):
        if request.get('model') != target or marker not in json.dumps(request.get('input')):
            return None
        state['requests'].append(request['model'])
        item = super().next_item(request)
        if item is not None:
            # Windows may declare exec inside an explicit tool namespace.
            for group in request.get('tools') or []:
                if group.get('name') and any(t.get('name') == item['name'] for t in group.get('tools') or []):
                    item['namespace'] = group['name']
                    break
            return item
        state['fixture_output'] = self.outputs[-1][-800:]
        return {'type': 'message', 'role': 'assistant',
                'content': [{'type': 'output_text', 'text': '已完成 ' + marker}]}


def install_and_import():
    if win:
        # Let inbox Windows PowerShell load its own modules, not the pwsh runner's.
        os.environ.pop('PSModulePath', None)
        backend, launch, executable = driver['windows_app'](work, report)
        record('windows_import')
        with zipfile.ZipFile(bundle) as archive:
            program = Path(archive.extract('Windows-x64/1.UseGoodAI中转快速接入助手.exe', work))
        assert program.read_bytes() == (bundle.parent/'usegoodai-quick-connect-windows-x64.exe').read_bytes()
        run(['powershell', '-NoProfile', '-File', str(tools/'windows_models_import.ps1'), '-Exe', str(program)], timeout=300)
        # Keep the original absolute model_catalog_json written by the GUI fixture.
        cfg = temp/'models-import-window/用户 目录/.codex/config.toml'
        shutil.copyfile(cfg, home/'config.toml')
        state['entry'] = 'Windows EXE'
        return backend, launch, executable

    backend = support['download_official_backend'](work, state)
    app = next((work/'app').glob('*.app'))
    dest = Path.home()/'Applications'/app.name
    dest.parent.mkdir(exist_ok=True)
    assert not dest.exists()
    backend = dest / backend.relative_to(app)
    shutil.move(app, dest)
    run(['/usr/bin/codesign', '--verify', '--deep', '--strict', str(dest)])
    run(['/usr/bin/ditto', '-x', '-k', str(bundle), str(work/'tools')])
    tool = work/'tools/Mac-Apple芯片/1.UseGoodAI中转快速接入助手.app'
    run(['/usr/bin/codesign', '--verify', '--deep', '--strict', str(tool)])
    (home/'config.toml').write_text('model = "gpt-6.1-sol"\n')
    observer = work/'check-window'
    run(['swiftc',str(repo/'tests/auto-connect/mac-window.swift'),'-o',str(observer)],timeout=155)
    run(['swiftc',str(repo/'tests/auto-connect/mac-security.swift'),'-o',str(work/'check-system')],timeout=155)
    run(['/usr/bin/open','-n',str(tool)])
    def screen(label,pattern,point=None):
        def inspect():
            result=subprocess.run([str(observer),str(tool),str(report/(label+'.png')),pattern,
                *(['click',*map(str,point)] if point else [])],capture_output=True,text=True,timeout=15)
            (report/(label+'.txt')).write_text(result.stdout+result.stderr)
            if result.returncode and ('wrongApp' in result.stdout or 'covered' in result.stdout):
                dismiss_python_prompt()
            return result.returncode==0
        wait(inspect,75)
    state['entry'] = 'Mac signed assistant (no quarantine)'
    record('mac_import')
    # Select only the local catalog through the actual picker. Verify the
    # foreground window, its text and composited pixels before every click.
    picker='一键接入.*Codex.*生图工具.*国产模型.*接入'
    screen('import',picker,(33,124))
    screen('deselect-image',picker,(33,177))
    screen('models-only',picker,(180,-45))
    screen('imported','导入成功.*国产模型.*已导入')
    assert (home/'usegoodai-models.managed.json').is_file()
    assert not (home/'auth.json').exists()
    assert not (home/'tools/usegoodai-imagines-tool/api-key').exists()
    assert subprocess.run(['pgrep','-x','Terminal'],capture_output=True).returncode==1
    screen('finish-import','导入成功.*完成',(180,-45))
    # "完成" returns to the picker on Mac. Close it as a user would, so a
    # successful config import cannot mask an inaccessible ChatGPT window.
    screen('close-assistant',picker,(13,14))
    def helper_closed():
        return subprocess.run(['pgrep','-f','^'+re.escape(str(tool/'Contents/MacOS/launcher'))],
                              capture_output=True).returncode == 1
    wait(helper_closed,20)
    state['picker_closed'] = True
    def launch():
        run(['/usr/bin/open', '-n', '-a', str(dest), '--args', '--remote-debugging-address=127.0.0.1',
             '--remote-debugging-port=9333', '--remote-allow-origins=http://127.0.0.1:9333'])
    return backend, launch, dest


def main():
    global exe
    record('install_and_import')
    backend, launch, exe = install_and_import()
    cfg = home / 'config.toml'
    original = cfg.read_text(encoding='utf-8-sig')
    config = tomllib.loads(original)
    catalog = Path(config['model_catalog_json'])
    rows = json.loads(catalog.read_text(encoding='utf-8-sig'))['models']
    managed = json.loads(catalog.with_name('usegoodai-models.managed.json').read_text(encoding='utf-8-sig'))
    assert len(managed) == 10 and config['model'] == 'gpt-6.1-sol'
    assert all(sum(m['slug'] == key for m in rows) == 1 for key in [*managed, target])
    assert 'persistent' in config['desktop']['enabled-reasoning-efforts']
    if win:
        # Store packages can launch normally even when Windows refuses to
        # execute resources/codex.exe directly outside the package context.
        installed = json.loads((report/'windows-app.json').read_text(encoding='utf-8-sig'))
        assert installed['codex']['signatureKind'] == 'Store' and installed['codex']['version']
        record('import_verified', official_app={'app_version': installed['codex']['version'],
               'sha256': installed.get('download', {}).get('sha256')}, managed=managed)
    else:
        record('import_verified', backend=run([str(backend), '--version']).strip(), managed=managed)
    model = Model()
    filename = marker + '.txt'
    cmd = (f'cmd.exe /d /c "echo {marker}>{filename} && cd"' if win else
           f'echo {marker} > {filename} && pwd')
    model.reset(cmd, 'code')
    server = support['serve'](model)
    if win:
        # The import preservation fixture uses approval_policy=never. For
        # the separate file task grant writes only to its sandbox workspace.
        assert config['approval_policy'] == 'never'
        original = original.replace('approval_policy = "never"', 'approval_policy = "on-request"')
        original = 'sandbox_mode = "workspace-write"\nwindows.sandbox = "unelevated"\n' + original
        state['task_sandbox'] = 'workspace-write, unelevated, on-request'
    cfg.write_text('model_provider="fixture"\ncheck_for_update_on_startup=false\n' + original +
                   '\n[model_providers.fixture]\nname="Fixture"\nwire_api="responses"\nrequires_openai_auth=false\n'
                   f'base_url="http://127.0.0.1:{server.server_port}/v1"\n', encoding='utf-8')
    if win:
        with (home/'auth.json').open('x', encoding='utf-8') as auth:
            json.dump({'OPENAI_API_KEY': 'sk-desktop-fixture-only'}, auth)
    else:
        run([str(backend), 'login', '--with-api-key'], input='sk-desktop-fixture-only\n')
    launch()
    record('onboarding')
    intro = (repo/'tests/chinese-onboarding.js').read_text(encoding='utf-8').replace(
        'What kind of work|', 'What kind of work|Which best describes your work|')
    intro = intro.replace('let action = null;', 'let action = null, target = null;')
    intro = re.sub(r'\b(go|skip|input|label|next)\.click\(\)', r'target=\1', intro)
    intro = intro.replace('text: text.slice(0, 3500), action,', '''text: text.slice(0, 3500), action,
            point:target?(()=>{const r=(target.labels?.[0]||target).getBoundingClientRect();
            return r.width&&r.height?{x:r.left+r.width/2,y:r.top+r.height/2}:null})():null,''')
    def ready():
        page = evaluate(intro)
        if page.get('point') and not page['done']:
            click(page['point'], 'onboard-' + str(time.time_ns()))
        return page['done']
    wait(ready, 240)
    record('main_window')
    capture('main')
    items = 'button,[role=option],[role=menuitem],[role=menuitemradio],[role=button],span'
    astra = r'^.{0,10}6\.3.*astra'
    record('picker_open')
    # A system window can dismiss the menu. Only retry menu navigation,
    # always using current visible controls and the native foreground check.
    for attempt in range(4):
        try:
            if not find(astra, items):
                click(wait(lambda:find(r'6\.1.*sol')), f'picker-{attempt}')
            if not find(astra, items):
                submenu = find(r'^(?:gpt[- ])?6\.1[- ]sol\s*[›>]?$', items)
                if not submenu:
                    continue
                click(submenu, f'submenu-{attempt}')
            if find(astra, items):
                capture('choices')
                option = find(astra, items)
                if option:
                    click(option, 'astra')
                    break
        except RuntimeError as exc:
            if 'Actual control is not in visible Codex foreground' not in str(exc):
                raise
    else:
        raise RuntimeError('Picker dismissed before selecting Astra')
    selected = wait(lambda:find(astra))
    record('astra_selected', selected=selected['text'])
    capture('selected')
    if win:
        # The effort popover remains over the composer after the model submenu closes.
        native('escape', 'close-effort')
    else:
        mac_input('close-effort',('escape',))
    prompt = '测试 ' + marker
    send = 'button[aria-label="Send"],button[aria-label="发送"]'
    editor = '[contenteditable=true],textarea'
    draft = """JSON.stringify([...document.querySelectorAll('[contenteditable=true],textarea')]
        .some(e => e.getClientRects().length && (e.value || e.innerText || '').includes(%s)))""" % json.dumps(marker)
    if win:
        (work/'prompt.txt').write_text(prompt, encoding='utf-8')
    for attempt in range(3):
        click(wait(lambda:find('', editor)), f'composer-{attempt}')
        if win:
            if not evaluate(draft):
                native('text', f'prompt-{attempt}')
            # The WSL first-run console can take focus during Ctrl+V.
            capture(f'draft-{attempt}')
        else:
            run(['/usr/bin/pbcopy'],input=prompt)
            mac_input(f'prompt-{attempt}',('paste',))
        time.sleep(1)
        if evaluate(draft):
            break
    else:
        raise RuntimeError('Test marker did not reach the visible composer')
    click(wait(lambda:find('', send)), 'send')
    if win:
        # Only resubmit a still-visible draft after first-use sandbox setup.
        time.sleep(3)
        def setting_up():
            text = driver['snapshot']()['text']
            return 'Finishing Windows setup' in text or 'creating a sandbox' in text
        if setting_up():
            record('windows_setup')
            wait(lambda:not setting_up(), 240)
            time.sleep(8)
        if not state['requests'] and evaluate(draft):
            click(wait(lambda:find('', send)), 'send-draft')
    record('task_submitted')
    def complete():
        if not model.outputs or '已完成 ' + marker not in driver['snapshot']()['text']:
            return False
        # Check the real job file, independent of shell output framing.
        for row in driver['results'](model.outputs[-1]):
            if row.get('exit_code') == 0 and row.get('output'):
                path = Path(row['output'].strip().splitlines()[-1]) / filename
                if path.is_absolute() and path.is_file() and path.read_text().strip() == marker:
                    return path
        if win:
            for path in (Path.home()/'Documents').rglob(filename):
                if path.read_text().strip() == marker:
                    return path
    result = wait(complete, 240)
    capture('complete')
    record('reopening', result=str(result), tools=model.tools_seen, synthetic_only=True)
    if win:
        run(['powershell', '-NoProfile', '-Command',
             'Get-Process | Where-Object { $_.Path -eq $env:OFFICIAL_EXE } | Stop-Process -Force'],
            env={**os.environ, 'OFFICIAL_EXE': str(exe)})
    else:
        run(['/usr/bin/pkill', '-TERM', '-f', '^' + re.escape(str(exe/'Contents/MacOS')) + '/'])
    def stopped():
        with socket.socket() as client:
            return client.connect_ex(('127.0.0.1', 9333)) != 0
    wait(stopped)
    launch()
    wait(ready, 120)
    if win:
        restore_from_taskbar()
    click(wait(lambda:find(r'^(New chat|新聊天)')), 'new-chat')
    current = wait(lambda:find(r'6\.[13].*(?:astra|sol)'))
    capture('reopened')
    if not re.search(astra, current['text'], re.I):
        click(current, 'reopened-picker')
        if not find(astra, items):
            click(wait(lambda:find(r'^(?:gpt[- ])?6\.1[- ]sol\s*[›>]?$', items)), 'reopened-submenu')
        wait(lambda:find(astra, items))
        capture('reopened-choices')
    assert Path(tomllib.loads(cfg.read_text(encoding='utf-8-sig'))['model_catalog_json']) == catalog
    record('passed', reopened_selection=current['text'])


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        try:
            state['window'] = driver['snapshot']()['text'][:1500]
            capture('failure')
        except Exception:
            pass
        record('failed', step=state['stage'], reason=str(exc)[:450])
        raise
    finally:
        if worker is not None:
            worker.stdin.close()
            worker.wait(timeout=20)
