"""Visible end-to-end picker tests using only synthetic data on isolated hosted VMs."""
import hashlib
import json
import os
from pathlib import Path
import platform
import runpy
import shutil
import socket
import ssl
import subprocess
import sys
import threading
import time
import tomllib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

if (os.environ.get('GITHUB_ACTIONS') != 'true' or os.environ.get('RUNNER_ENVIRONMENT') != 'github-hosted'
        or sys.platform not in ('win32', 'darwin') or not __debug__):
    raise SystemExit('Disposable GitHub hosted desktops only, assertions required')
WIN = sys.platform == 'win32'
HERE = Path(__file__).resolve().parent
if WIN:
    checkpoint = runpy.run_path(str(HERE.parent/'windows-x64/checkpoint.py'))['checkpoint']
TEMP = Path(os.environ['RUNNER_TEMP'])
WORK = TEMP / 'picker-fixture'
REPORT = TEMP / 'picker-report'
PROGRAM = Path(sys.argv[1]).resolve(strict=True)
MODE = sys.argv[2]
assert MODE in ('batch', 'legacy')
REPORT.mkdir(exist_ok=True)
WORK.mkdir(mode=0o700)
support = runpy.run_path(str(HERE.parent / 'image-progress-codex.py'))
host = support['API_HOST']
codex = Path.home() / '.codex'
image = codex / 'tools/usegoodai-imagines-tool'
keys = {app: ('test-' + app).ljust(128, 'x') for app in ('codex', 'image')}
events = []
report = dict(mode=MODE, sha=os.environ['GITHUB_SHA'], computer=platform.platform(),
              architecture=platform.machine(), events=events, success=False)


def run(command, timeout=80, **kwargs):
    return subprocess.run(command, timeout=timeout, check=True, **kwargs)


def wait_for(fn, message, timeout=65):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        if fn():
            return
        time.sleep(0.3)
    raise RuntimeError(message)


class FixtureServer(ThreadingHTTPServer):
    # On macOS a non-root user may bind a low port only on the wildcard
    # address. Accept requests exclusively from this disposable runner.
    def verify_request(self, request, address):
        return address[0] == '127.0.0.1'


class SyntheticSite(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, status, data, mime='application/json'):
        if isinstance(data, dict):
            data = json.dumps(data).encode()
        self.send_response(status)
        self.send_header('Content-Type', mime)
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        path = urlsplit(self.path).path
        if self.headers.get('Host') not in (host, host + ':443'):
            self.send(400, {})
            return
        credential = self.headers.get('Authorization')
        label = next((app for app, value in keys.items() if credential == 'Bearer '+value), '')
        events.append({'path':path, 'credential':label if not credential or label else 'wrong'})
        if path == '/v1/usage':
            if not label:
                return self.send(401, {'code':'INVALID_API_KEY'})
            return self.send(403, {'code':'INSUFFICIENT_BALANCE' if label=='codex' else 'ACCESS_DENIED'})
        if credential:
            return self.send(400, {})
        if path == '/auto-connect.json' and MODE == 'batch':
            return self.send(200, {'version':1})
        if path == '/auto-connect' and MODE == 'batch':
            page = (HERE / 'auto-connect.html').read_bytes()
            return self.send(200, b'<!doctype html><meta name="desktop-test">'+page.split(b'\n',1)[1],
                             'text/html; charset=utf-8')
        if path in ('/website.mjs','/fixture.mjs') and MODE == 'batch':
            return self.send(200, (HERE/path[1:]).read_bytes(), 'text/javascript; charset=utf-8')
        if MODE == 'legacy' and path in ('/keys','/auto-connect.json'):
            # Match the guest locale. Edge can cover the button with a
            # translation prompt on the English Safari fixture.
            page = (HERE/'desktop-keys.html').read_text(encoding='utf-8')
            if WIN:
                page = (page.replace('lang="en"', 'lang="zh-CN"').replace('Test import keys', 'API 密钥')
                        .replace('Import Codex', '一键导入 Codex').replace('Import Image', '一键导入生图工具'))
            return self.send(200, page.encode(), 'text/html; charset=utf-8')
        if path in ('/clicked/codex','/clicked/image'):
            return self.send(200,{})
        return self.send(404, {})


def mac_observe(stage):
    patterns = {
        'start':'一键接入.*Codex.*生图工具.*国产模型.*接入',
        # Vision on macOS 15 reads the small lower hint's 缺 and 生 as
        # 錶 and 牛. Check the full row name, waiting state and retry text too.
        'legacy':'Codex.*生图工具.*等待中.*等待中.*还.{1,2}Codex.*[生牛]图工具.*创建密钥.*重试',
        'partial':'(?=.*已导入2项.1项未完成)(?=.*生图工具)(?=.*等待中)(?=.*还.{1,2}[生牛]图工具.*创建密钥)(?=.*重试)',
        'duplicate':'(?=.*已导入2项.1项未完成)(?=.*生图工具)(?=.*等待中)(?=.*还.{1,2}[生牛]图工具.*创建密钥)(?=.*重试)',
        'finish':'导入成功.*余额不足.*IP',
    }
    extra = ['click','180','-45'] if stage == 'start' else []
    for i in range(27):
        result = subprocess.run([str(WORK/'window'),str(PROGRAM),str(REPORT/(stage+'.png')),
                                 patterns[stage],*extra],capture_output=True, text=True,timeout=15)
        (REPORT / (stage+'.txt')).write_text(result.stdout + result.stderr)
        if result.returncode == 0:
            if stage in ('legacy','partial','duplicate'):
                assert '导入成功' not in result.stdout
            print('PASS composited screen',stage,result.stdout.splitlines()[-1],flush=True)
            return
        if 'UserNotificationCenter' in result.stdout and 'python_prompt' not in report:
            action = subprocess.run([str(WORK/'system'),str(REPORT/'python-network.png'),'python'],
                                    capture_output=True, text=True,timeout=120)
            (REPORT/'python-network.txt').write_text(action.stdout + action.stderr)
            report['python_prompt'] = 'denied' if action.returncode==0 else 'unrecognized'
        if i in (4,12) and 'wrongApp' in result.stdout:
            # A successful delivery can leave the browser frontmost. Return
            # via the normal application entry, then inspect the actual window.
            foreground = run(['osascript','-e','tell application "System Events" to get name of first application process whose frontmost is true'],
                             capture_output=True,text=True).stdout.strip()
            if foreground in ('Safari','Google Chrome'):
                shutil.copyfile(REPORT/'blocked-desktop.png',REPORT/(stage+'-browser.png'))
                run(['open',str(PROGRAM)])
                report['manual_return'] = True
        time.sleep(1)
    raise RuntimeError('No visible evidence for '+stage)


def observe(stage):
    report['stage'] = stage
    if not WIN:
        return mac_observe(stage)
    run(['powershell.exe','-NoProfile','-NonInteractive','-File',str(HERE/'desktop-window.ps1'),
         '-Exe',str(PROGRAM),'-Stage',stage,'-EvidenceDir',str(REPORT)],timeout=155)
    checkpoint('Picker '+stage, REPORT)


def legacy_link(app):
    # Use the visible browser with its actual system Open dialog. Opening
    # the protocol directly from a test process cannot prove this path.
    path = '/clicked/'+app
    count = sum(event['path']==path for event in events)
    label = f'{app}-{count+1}'
    report['stage'] = 'website-'+label
    if WIN:
        run(['powershell.exe','-NoProfile','-NonInteractive','-File',str(HERE/'desktop-site.ps1'),
             '-Exe',str(PROGRAM),'-App',app,'-Label',label,'-EvidenceDir',str(REPORT)],timeout=115)
        checkpoint('Browser '+label, REPORT)
    else:
        run(['open','-a','Safari'])
        def button(action):
            time.sleep(1)
            result = subprocess.run([str(WORK/'system'), str(REPORT/f'{label}-{action}.png'),action],
                                    capture_output=True,text=True,timeout=20)
            (REPORT/f'{label}-{action}.txt').write_text(result.stdout+result.stderr)
            if result.returncode not in (0,10,11):
                raise RuntimeError('Could not recognize browser screen')
            return result.returncode in (0,11)
        wait_for(lambda:button(app), 'Safari legacy page not visible',30)
        wait_for(lambda:button('importPrompt'), 'Safari Open dialog not confirmed',30)
    wait_for(lambda:sum(event['path']==path for event in events)==count+1,'No user click for '+label,12)


def url_handler():
    query = ('ObjC.import("AppKit"); var u=$.NSWorkspace.sharedWorkspace.'
             'URLForApplicationToOpenURL($.NSURL.URLWithString("usegoodai://import")); '
             'u.isNil() ? "" : u.path.js')
    path = run(['osascript','-l','JavaScript','-e',query],capture_output=True,text=True).stdout.strip()
    return Path(path).resolve() if path else None


def install_previous_mac():
    # The VM is disposable. Simulate a previous download which already
    # handles imports, then launch the candidate only via normal Finder open.
    import plistlib
    bundle = HERE.parents[1]/'docs/public/download/previous/usegoodai-tools.zip'
    old_root = WORK/'previous'
    run(['ditto','-x','-k',str(bundle),str(old_root)])
    old = next(old_root.glob('Mac-*/1.*.app')).resolve(strict=True)
    meta = plistlib.loads((old/'Contents/Info.plist').read_bytes())
    assert meta['CFBundleIdentifier']=='com.usegoodai.codex-config'
    run(['codesign','--verify','--deep','--strict',str(old)])
    run(['/System/Library/Frameworks/CoreServices.framework/Frameworks/'
         'LaunchServices.framework/Support/lsregister','-f',str(old)])
    wait_for(lambda:url_handler()==old,'Previous download was not registered',15)
    report['prior_handler']=meta['CFBundleShortVersionString']


def prepare():
    assert not codex.exists() or not any(codex.iterdir()), 'Refusing pre-existing Codex configuration'
    if WIN:
        os.environ['WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS']='--force-renderer-accessibility'
        os.environ.pop('PSModulePath',None)
        report['executable'] = hashlib.sha256(PROGRAM.read_bytes()).hexdigest()
        # Prepare a first-run-complete Edge session, as in the separate
        # browser tests. The helper must still use the OS default browser.
        edge=next(Path(os.environ[root])/'Microsoft/Edge/Application/msedge.exe'
                  for root in ('ProgramFiles(x86)','ProgramFiles')
                  if (Path(os.environ[root])/'Microsoft/Edge/Application/msedge.exe').is_file())
        subprocess.Popen([str(edge),'--no-first-run','--no-default-browser-check',
                          '--force-renderer-accessibility','about:blank'])
        report['edge_prepared']=True
        time.sleep(5)
    else:
        assert platform.machine()=='arm64'
        if MODE=='legacy':
            install_previous_mac()
        run(['codesign','--verify','--deep','--strict',str(PROGRAM)])
        run(['swiftc',str(HERE/'mac-security.swift'),'-o',str(WORK/'system')],timeout=165)
        run(['swiftc',str(HERE/'mac-window.swift'),'-o',str(WORK/'window')],timeout=165)
        report['executable']=hashlib.sha256((PROGRAM/'Contents/MacOS/launcher').read_bytes()).hexdigest()
        support['mac'].download_official_backend(WORK,report)
        app = next((WORK/'app').glob('*.app'))
        destination = Path.home()/'Applications'/app.name
        destination.parent.mkdir(exist_ok=True)
        assert not destination.exists()
        shutil.move(app,destination)
        run(['codesign','--verify','--deep','--strict',str(destination)])
    codex.mkdir(mode=0o700,exist_ok=True)
    # The helper must ignore a custom Codex directory on this path.
    os.environ['CODEX_HOME'] = str(WORK/'unused')
    if WIN:
        assert platform.machine() == 'AMD64' and os.environ['X64_SUITE'] == 'picker'
        paths={name:Path('C:/OEM/local-site')/(name+'.pem') for name in ('cert','key','ca')}
        assert all(p.is_file() for p in paths.values())
        report['impersonation'] = {'preparedBy': 'Windows OEM', 'resolved': socket.gethostbyname(host)}
    else:
        paths = support['make_certificates'](WORK)
        support['impersonate_api'](paths,report)
        assert all(step['code']==0 for step in report['impersonation']['steps'])
    assert socket.gethostbyname(host)=='127.0.0.1'
    server=FixtureServer(('127.0.0.1' if WIN else '0.0.0.0',443),SyntheticSite)
    tls=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(str(paths['cert']),str(paths['key']))
    server.socket=tls.wrap_socket(server.socket,server_side=True)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    return server


def scenario():
    if WIN:
        subprocess.Popen([str(PROGRAM)])
    else:
        run(['open',str(PROGRAM)])
    observe('start')
    if MODE=='legacy':
        wait_for(lambda:any(e['path']=='/keys' for e in events),'Missing legacy browser request')
        observe('legacy')
        if not WIN:
            report['registered_handler']=str(url_handler())
            assert url_handler()==PROGRAM,'macOS is sending links to a different app'
        assert not (codex/'auth.json').exists() and not (image/'api-key').exists()
        legacy_link('codex')
        observe('partial')
        assert json.loads((codex/'auth.json').read_text())['OPENAI_API_KEY']==keys['codex']
        assert not (image/'api-key').exists()
        first_import=(codex/'config.toml').stat().st_mtime_ns
        legacy_link('codex')
        time.sleep(3)
        observe('duplicate')
        assert not (image/'api-key').exists() and (codex/'config.toml').stat().st_mtime_ns==first_import
        legacy_link('image')
    else:
        wait_for(lambda:any(e['path']=='/fixture.mjs' for e in events),'No batch browser session')
    wait_for(lambda: (image/'api-key').is_file() and (codex/'auth.json').is_file(),
             'Missing credential after browser flow')
    observe('finish')
    config=tomllib.loads((codex/'config.toml').read_text(encoding='utf-8-sig'))
    assert config['model_providers'][config['model_provider']]['base_url']=='https://'+host
    assert json.loads((codex/'auth.json').read_text())['OPENAI_API_KEY']==keys['codex']
    assert (image/'api-key').read_text().strip()==keys['image']
    assert (image/('usegoodai-imagines-tool.exe' if WIN else 'usegoodai-imagines-tool')).is_file()
    assert not (WORK/'unused').exists()
    if not WIN:
        catalog=Path(config['model_catalog_json'])
        assert catalog.is_file() and len(json.loads(catalog.read_text())['models'])>0
        assert subprocess.run(['pgrep','-x','Terminal'],capture_output=True).returncode==1
    paths=[event['path'] for event in events]
    assert paths.count('/auto-connect.json')==1
    if MODE=='legacy':
        assert [p for p in paths if p.startswith('/clicked/')]==['/clicked/codex','/clicked/codex','/clicked/image']
    assert (paths.count('/keys'),paths.count('/auto-connect'))==((1,0) if MODE=='legacy' else (0,2))
    assert [event['credential'] for event in events if event['credential']]==['codex','image']
    if WIN and MODE == 'batch':
        # A refusal from the mapped local endpoint must still allow writing
        # both local keys. Prove new writes, not just the previous success.
        server.shutdown()
        server.server_close()
        with socket.socket() as test:
            test.settimeout(3)
            assert test.connect_ex((host,443)) != 0, 'Fixture still reachable'
        files = [codex/'auth.json', codex/'config.toml', image/'api-key']
        previous = {p:p.stat().st_mtime_ns for p in files}
        observe('reconnect')
        observe('offline')
        assert all(p.stat().st_mtime_ns > previous[p] for p in files)
        assert json.loads(files[0].read_text())['OPENAI_API_KEY'] == keys['codex']
        assert tomllib.loads(files[1].read_text(encoding='utf-8-sig')) == config
        assert files[2].read_text().strip() == keys['image']
        report['offline_rewrite'] = True
        # A working Codex must remain untouched when only the image key is
        # missing. Keep the fixture offline through both attempts.
        unchanged = [(p.stat().st_mtime_ns, p.read_bytes()) for p in files[:2]]
        files[2].unlink()
        observe('reopen')
        observe('image-only')
        observe('missing')
        assert not files[2].exists()
        observe('paste')
        observe('recovered')
        assert files[2].read_text().strip() == keys['image']
        assert unchanged == [(p.stat().st_mtime_ns, p.read_bytes()) for p in files[:2]]
        report['image_only_recovered'] = True
    report['success']=True


server=None
hosts=support['win'].HOSTS if WIN else Path('/etc/hosts')
saved=hosts.read_bytes()
try:
    server=prepare()
    scenario()
except Exception:
    if WIN:
        subprocess.run(['powershell.exe','-NoProfile','-NonInteractive','-File',str(HERE/'desktop-window.ps1'),
                        '-Exe',str(PROGRAM),'-Stage','diagnostic','-EvidenceDir',str(REPORT)],timeout=35)
    raise
finally:
    if server:
        server.shutdown()
        server.server_close()
    if not WIN:
        subprocess.run(['sudo','tee',str(hosts)],input=saved,stdout=subprocess.DEVNULL,check=True)
    (REPORT/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
    print(json.dumps({'success':report['success'],'events':events},ensure_ascii=False))
