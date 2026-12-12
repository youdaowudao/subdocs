"""Files sent to an isolated Windows x64 guest. No checkout or runner credentials."""
from pathlib import Path
import hashlib
import json
import os
import re
import runpy
import subprocess
import sys
import zipfile

REPO = Path(__file__).resolve().parents[2]
TOOLS = {
    'python': ('https://www.python.org/ftp/python/3.13.7/python-3.13.7-embed-amd64.zip',
               'f6cca216a359be84797cabb54149ce5e062afb16cc7567eb7fc51cacb2d86b65'),
    'node22': ('https://nodejs.org/dist/v22.18.0/node-v22.18.0-win-x64.zip',
               'c95d8a7e1c99e669cc08c9f1176e068c1f50847c37908fcb8c35b62482366511'),
    'node': ('https://nodejs.org/dist/v24.12.0/node-v24.12.0-win-x64.zip',
             '9c125f61ae947b52e779095830f9cac267846a043ef7192183c84016aaad2812'),
    'go': ('https://dl.google.com/go/go1.25.0.windows-amd64.zip',
           '89efb4f9b30812eee083cc1770fdd2913c14d301064f6454851428f9707d190b'),
    'pwsh': ('https://github.com/PowerShell/PowerShell/releases/download/v7.5.3/PowerShell-7.5.3-win-x64.zip',
             '31588931dfcb752d1943f5e633a55337e2f12af0803d670db6d90c5937222818'),
}


def provision(tools, name):
    url, digest = TOOLS[name]
    archive = tools / ('node.zip' if name == 'node22' else name + '.zip')
    subprocess.run(['curl', '-q', '-fsSL', '--retry', '3', '--max-time', '240',
                    '-o', str(archive), url], check=True, timeout=550)
    with archive.open('rb') as stream:
        if hashlib.file_digest(stream, 'sha256').hexdigest() != digest:
            raise ValueError('Unexpected tool digest: ' + name)


def prepare(oem, shared, suite, variant):
    if not re.fullmatch('[a-z][a-z0-9-]*', suite) or not (REPO / 'tests/windows-x64' / (suite+'.ps1')).is_file():
        raise ValueError('Unrecognized desktop test')
    if not re.fullmatch('[a-zA-Z0-9._-]{0,80}', variant):
        raise ValueError('Invalid desktop test variant')
    preview = os.environ.get('PREVIEW_ORIGIN', '')
    if preview and not re.fullmatch(r'https://[a-f0-9]+\.subdocs\.pages\.dev', preview):
        raise ValueError('Unexpected preview origin')
    source = REPO / 'docs/public/download'
    exe = 'usegoodai-quick-connect-windows-x64.exe'
    checksum = hashlib.sha256((source / exe).read_bytes()).hexdigest()
    with zipfile.ZipFile(source / 'usegoodai-tools.zip') as package:
        bundled = hashlib.sha256(package.read('Windows-x64/1.UseGoodAI中转快速接入助手.exe')).hexdigest()
    if checksum != bundled or checksum != json.loads((source / exe).with_suffix('.json').read_text())['sha256']:
        raise ValueError('Windows EXE, ZIP and manifest must agree')
    config = dict(suite=suite, variant=variant, preview=preview, sha=os.environ['GITHUB_SHA'], digest=checksum)
    (oem / 'test.json').write_text(json.dumps(config))
    (oem / 'run.ps1').write_bytes((REPO / 'tests/windows-x64/run.ps1').read_bytes())
    # Include tracked test inputs only. Never copy .git, a local directory,
    # ignored build data, shell history or credentials into the VM.
    paths = ['tests', 'usegoodai-codex-installer/quick-connect', 'usegoodai-codex-installer/install',
             'docs/public/install', 'docs/public/download/'+exe, 'docs/public/download/previous/'+exe,
             'docs/public/download/'+str(Path(exe).with_suffix('.json')), 'docs/quick-start.md', 'docs/restore-codex-config.md']
    if suite == 'chinese-cases':
        core = 'usegoodai-codex-installer/codex-zh/windows/Enable-CodexI18nCurrentCache.ps1'
        paths.append(core)
    if suite == 'domestic':
        paths.append('docs/public/download/usegoodai-tools.zip')
    tracked = subprocess.check_output(['git','ls-files','-z','--',*paths], cwd=REPO).decode().split('\0')
    if suite == 'chinese-cases' and core not in tracked:
        raise ValueError('Missing localization script in the Windows payload')
    with zipfile.ZipFile(shared / 'repo.zip', 'w', zipfile.ZIP_DEFLATED, compresslevel=1) as dest:
        for name in filter(None, tracked):
            if (REPO / name).is_symlink():
                raise ValueError('Unexpected link: '+name)
            dest.write(REPO / name, name)
        if suite == 'historical':
            old = Path(os.environ['RUNNER_TEMP'])/'historical'/'1.UseGoodAI中转快速接入助手.exe'
            data = old.read_bytes()
            if hashlib.sha256(data).hexdigest() != '4b484bde826097d591e775cee190be946e624b0a7991447abdda1269b1816786':
                raise ValueError('Expected the archived Windows 1.2.4 candidate')
            dest.writestr('candidate/'+old.name, data)
    tools = shared / 'tools'
    tools.mkdir()
    required = set()
    if suite != 'start':
        required.add('python')
    if suite in {'helper', 'antigravity', 'entrypoints', 'claude', 'browsers'}:
        required.add('go')
    if suite in {'helper', 'antigravity', 'entrypoints', 'claude'}:
        required.add('pwsh')
    if suite in {'helper', 'antigravity', 'image-upgrade'}:
        required.add('node')
    if suite == 'historical':
        required.add('pwsh')
        if variant == 'entry':
            required.add('node')
    if suite == 'media' and variant.startswith(('progress-', 'vpn-')):
        required.add('node22')
        if variant == 'progress-pwsh7':
            required.add('pwsh')
    for name in sorted(required):
        provision(tools, name)
    if suite in {'domestic', 'claude'} or (suite == 'media' and not variant.startswith('vpn-')):
        subprocess.run([sys.executable, '-m', 'pip', 'install', '--only-binary=:all:', '--no-compile',
                        '--platform', 'win_amd64', '--python-version', '3.13', '--target', str(tools/'packages'),
                        'cryptography==44.0.0', 'websocket-client==1.9.0'], check=True, timeout=150)
    if suite in {'picker', 'historical'}:
        # Install the ephemeral fixture CA and hosts entry at VM provisioning
        # time. Edge, WebView2 and the helper run as the ordinary desktop user.
        folder = oem/'local-site'
        folder.mkdir()
        runpy.run_path(str(REPO/'tests/image-progress-codex.py'))['make_certificates'](folder)
    return config
