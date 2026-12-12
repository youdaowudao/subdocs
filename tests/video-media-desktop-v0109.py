#!/usr/bin/env python3
"""Drive the real Codex desktop with synthetic video generation and direct media storage."""
import argparse
import base64
import io
from contextlib import closing
import http.server
import json
import os
import pathlib
import queue
import re
import runpy
import shutil
import subprocess
import threading
import time

from websocket import create_connection

fixture_module = runpy.run_path(str(pathlib.Path(__file__).with_name('async-fixture.py')))
repo = pathlib.Path(__file__).resolve().parents[1]
support = runpy.run_path(str(repo/'tests/image-vpn-proxy-mac.py'))
network = runpy.run_path(str(repo/'tests/image-progress-codex.py'))
media_module = runpy.run_path(str(pathlib.Path(__file__).with_name('video-media-v0109.py')))
speech_module = runpy.run_path(str(pathlib.Path(__file__).with_name("speech-fixture.py")))
billing_module=runpy.run_path(str(pathlib.Path(__file__).with_name('video-billing-v01012.py')))
FOLLOWUP = "同步旁白失败后继续验收"
PLACEHOLDER = 'UseGoodAI image and video desktop acceptance'
CDP = 'http://127.0.0.1:9333'


class NativeInputFailure(Exception):
    """An uncertain native action must never enter the DOM-read retry loop."""


def run(args, timeout=180, **options):
    if os.name == 'nt':
        # Test helpers must not create a console over the actual App window.
        # GUI activation and all mouse/keyboard checks still use the desktop.
        options.setdefault('creationflags', subprocess.CREATE_NO_WINDOW)
    result = subprocess.run(args, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=timeout, **options)
    if result.returncode:
        raise RuntimeError(f'{pathlib.Path(args[0]).name}: {result.returncode} {result.stderr[-1000:]}')
    return result.stdout


def snapshot():
    return evaluate('''JSON.stringify({text:document.body.innerText.slice(0,3000),
      controls:[...document.querySelectorAll('button,[contenteditable=true],textarea')].filter(e=>e.getClientRects().length)
        .map(e=>({text:e.innerText?.trim(),aria:e.getAttribute('aria-label'),title:e.getAttribute('title'),testid:e.getAttribute('data-testid')})),
      images:[...document.images].map(e=>({alt:e.alt,width:e.naturalWidth,height:e.naturalHeight}))})''')


def endpoint():
    import urllib.request
    with urllib.request.urlopen(CDP+'/json/list',timeout=2) as response:
        targets = json.load(response)
    pages = [t for t in targets if t.get('type')=='page' and 'webSocketDebuggerUrl' in t]
    return next(t for t in pages if 'index.html' in t.get('url','')) if any('index.html' in t.get('url','') for t in pages) else pages[0]


def cdp(*events):
    target = endpoint()
    values=[]
    with closing(create_connection(target['webSocketDebuggerUrl'],timeout=10,suppress_origin=True)) as socket:
        for ident,(method,params) in enumerate(events,1):
            socket.send(json.dumps({'id':ident,'method':method,'params':params}))
            while (reply:=json.loads(socket.recv())).get('id') != ident:
                pass
            if 'error' in reply:
                raise RuntimeError(reply['error'])
            values.append(reply['result'])
    return values


def evaluate(expression):
    value=cdp(('Runtime.evaluate',{'expression':expression,'returnByValue':True}))[0]
    if 'exceptionDetails' in value:
        raise RuntimeError(value['exceptionDetails'])
    return json.loads(value['result']['value'])


def results(text):
    envelope=text.rfind('{"exit_code":')
    if envelope>=0:
        text=text[envelope:]
    for line in text.splitlines():
        try: value=json.loads(line)
        except ValueError: continue
        if isinstance(value,dict):
            for stream in ("output","stderr"):
                if isinstance(value.get(stream),str):
                    yield from results(value[stream])
            yield value

class Model:
    """A scripted model only compares the normal invocation of the installed tool."""
    def __init__(self, commands, execution, workspace, fixture):
        self.commands=commands; self.execution=execution; self.workspace=workspace; self.fixture=fixture
        self.index=0; self.started=False; self.prompt_seen=False; self.results=[]
        self.outputs=[];self.request_shapes=[];self.models=[];self.background_models=[];self.error=''
        self.mode='';self.result=None

    @staticmethod
    def message(text):
        return {'type':'message','role':'assistant','content':[{'type':'output_text','text':text}]}

    def next_item(self, request):
        selected=request.get('model')
        if selected!='gpt-6.2-sol':
            self.background_models.append(selected);return self.message('权限验收')
        self.models.append(selected)
        inputs=[x for x in request.get('input') or [] if isinstance(x,dict)]
        outputs=[x for x in inputs if str(x.get('type','')).endswith('call_output')]
        defs=(request.get('tools') or [])+[t for x in inputs if x.get('type')=='additional_tools' for t in x.get('tools',[])]
        tools={}
        def register(entries,ns=None):
            for e in entries:
                if e.get('tools'):register(e['tools'],e.get('name') or ns)
                elif e.get('name'):tools[e['name'].rsplit('.',1)[-1]]=ns
        register(defs)
        self.request_shapes.append({'model':selected,'tools':sorted(tools),'inputs':[x.get('type') for x in inputs]})
        def call(name,args):
            item={'type':'function_call','name':name,'arguments':json.dumps(args)}
            if tools.get(name):item['namespace']=tools[name]
            return item
        def next_command():
            label,cmd,wd=self.commands[self.index]
            self.mode='code_mode'
            assert 'exec' in tools
            first,rest=self.execution.split('\n',1)
            wd_js=json.dumps(str(wd)) if wd is not None else 'undefined'
            code=first+'\nconst cmd='+json.dumps(cmd)+';\nconst workdir='+wd_js+';\n'+rest
            item={'type':'custom_tool_call','name':'exec','input':code}
            if tools.get('exec'):item['namespace']=tools['exec']
            return item
        if self.index == len(self.commands):
            if FOLLOWUP in json.dumps(inputs, ensure_ascii=False):
                self.followup_seen=True
                return self.message('继续验收结束：前次旁白受理状态未确认，不重新提交。')
            return self.message('素材验收结束：已取得实际工具结果。')
        if not self.started:
            if PLACEHOLDER not in json.dumps(inputs,ensure_ascii=False):
                return self.message('等待明确的验收任务。')
            self.prompt_seen=True;self.started=True
            return next_command()
        if not outputs:
            self.error='foreground request without previous response'
            return self.message('权限验收结束：测试驱动未取得上次输出。')
        latest=support['output_text'](outputs[-1]);self.outputs.append(latest)
        cell=re.search(r'Script running with cell ID (\S+)',latest)
        if cell and 'wait' in tools:return call('wait',{'cell_id':cell[1],'yield_time_ms':1000})
        pending=re.search(r'(?:session ID|session_id["\s:]*)\s*(\d+)',latest,re.I)
        if 'write_stdin' in tools and pending:return call('write_stdin',{'session_id':int(pending[1]),'chars':'','yield_time_ms':1000,'max_output_tokens':16000})
        # A command is never automatically repeated, and each label uses a unique task tag.
        label,_,_=self.commands[self.index]
        self.results.append({'label':label,'result':latest})
        self.index+=1
        if self.index<len(self.commands):return next_command()
        self.result={'completed':len(self.results)}
        links=[]
        for item in self.results:
            if item['label'] in ('speech_inline','speech_file'):
                for value in results(item['result']):
                    if value.get('ok') and value.get('output_file'):
                        links.append('[打开旁白音频](<'+value['output_file']+'>)')
                        break
        return self.message('素材验收结束：已取得实际工具结果。\n'+'\n'.join(links)+'\n最后一笔旁白失败，不重发。')


def windows_app(work, report):
    existing=(repo/'tests/codex-chinese-desktop.ps1').read_text(encoding='utf-8-sig')
    start=existing.index('function Save-Report')
    end=existing.index('# ---------- Runner first-use screen')
    launcher=work/'launch.ps1'
    prelude="""param([string]$Work, [string]$ReportFile, [string]$Mode)
$ErrorActionPreference='Stop'
$temp=$Work
$reportPath=$ReportFile
$report=[ordered]@{}
"""
    operations="""
Install-Codex
if ($Mode -eq 'launch') {
    $null = Start-Codex '--remote-debugging-address=127.0.0.1 --remote-debugging-port=9333 --remote-allow-origins=http://127.0.0.1:9333'
}
$backend = Get-ChildItem -Path $script:codex.Dir -Recurse -Filter codex.exe | Where-Object FullName -Match 'resources' | Select-Object -First 1
Write-Output ('APP='+$script:codex.Exe)
if ($backend) { Write-Output $backend.FullName }
"""
    launcher.write_text(prelude+existing[start:end]+operations,encoding='utf-8-sig')
    script_report=report/'windows-app.json'
    command=['powershell','-NoProfile','-ExecutionPolicy','Bypass','-File',str(launcher),str(work),str(script_report)]
    out=run([*command,'install'],timeout=420).strip().splitlines()
    assert out and pathlib.Path(out[-1]).is_file(), 'Official Windows Codex backend not found'
    executable=pathlib.Path(next(line[4:] for line in out if line.startswith('APP=')))
    assert executable.is_file()
    return pathlib.Path(out[-1]), lambda:run([*command,'launch'],timeout=180), executable


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--tool',required=True,type=pathlib.Path)
    parser.add_argument('--output',required=True,type=pathlib.Path)
    parser.add_argument('--audio',required=True,type=pathlib.Path)
    args=parser.parse_args()
    assert os.environ.get('GITHUB_ACTIONS')=='true' and os.environ.get('RUNNER_ENVIRONMENT')=='github-hosted'
    report=args.output.resolve()
    report.mkdir(parents=True,exist_ok=True)
    work=report.parent/'desktop-work'
    work.mkdir(exist_ok=True)
    home=pathlib.Path.home()/'.codex'
    assert not any((home/x).exists() for x in ('auth.json','config.toml','sessions'))
    state={'platform':os.name,'status':'starting'}

    def save(**values):
        state.update(values)
        (report/'report.json').write_text(json.dumps(state,ensure_ascii=False,indent=2),encoding='utf-8')
        print(state['status'],flush=True)

    def retry(fn,seconds):
        deadline=time.monotonic()+seconds
        while time.monotonic()<deadline:
            try:
                value=fn()
                if value:
                    return value
            except (OSError,ValueError,IndexError,RuntimeError) as error:
                state['last_observation']=str(error)[-600:]
            time.sleep(1)
        raise RuntimeError('Timed out waiting for desktop. '+str(state.get('last_observation','')))

    def stable_location(read):
        # Require two consecutive matching locations across retry's one-second
        # interval before native input can use an animated menu control.
        previous=None
        def sample():
            nonlocal previous
            prior=previous
            previous=None
            current=read()
            previous=current
            if current and prior and current['text']==prior['text'] and all(
                abs(current[axis]-prior[axis])<0.5 for axis in ('x','y')):
                return current
            return None
        return sample

    save()
    fixture=None
    input_worker=None
    try:
        if os.name=='nt':
            backend,launch,app_executable=windows_app(work,report)
        else:
            backend=support['download_official_backend'](work,state)
            app=next((work/'app').glob('*.app'))
            run(['/usr/bin/codesign','--verify','--deep','--strict',str(app)])
            launch=lambda:run(['/usr/bin/open','-n','-a',str(app),'--args','--remote-debugging-address=127.0.0.1','--remote-debugging-port=9333','--remote-allow-origins=http://127.0.0.1:9333'])
        save(status='official_app_installed',backend_version=run([str(backend),'--version']).strip())
        candidate=work/args.tool.name
        shutil.copyfile(args.tool,candidate)
        tool,env=fixture_module['install'](candidate,home,os.environ)
        save(status='candidate_installed',candidate_sha256=support['digest'](tool),candidate_version=run([str(tool),'version'],env=env).strip())
        assert state['candidate_version']=='0.10.13' and state['candidate_sha256']==support['digest'](args.tool)
        workspace=work/'视频 素材验收'
        paths=media_module['inputs'](workspace)
        fixture=media_module['MediaFixture'](paths,'retry')
        skill=home/'skills/usegoodai-image-video/SKILL.md'
        assert str(tool) in skill.read_text(encoding='utf-8')
        installed_video=(skill.parent/'references/video.md').read_text(encoding='utf-8')
        assert '本机视频完整路径' in installed_video
        assert '自动重试一次' in installed_video
        argv=media_module['args_for'](tool,workspace,paths,'actual-mixed-media-001')
        argv[argv.index('--output-dir')+1]='.'
        assert all(flag in installed_video for flag in ('--allow-inline-image','--inline-image-max-bytes','--inline-image-total-max-bytes'))
        solo=argv[:argv.index('--video')]
        solo[solo.index('--task-tag')+1]='actual-local-image-001'
        solo[solo.index('--output-name')+1]='单图参考视频'
        solo += ['--image',str(paths[2]),'--allow-inline-image','--max-reference-images','1',
                 '--max-reference-videos','1','--max-reference-audios','2','--max-reference-total','4',
                 '--inline-image-max-bytes','8192','--inline-image-total-max-bytes','8192','--max-create-body-bytes','65536']
        url_only=argv[:argv.index('--video')]
        url_only[url_only.index('--task-tag')+1]='actual-url-only-001'
        url_only[url_only.index('--output-name')+1]='链接参考视频'
        url_only+=['--image','https://example.invalid/reference.png']
        edit=[str(tool),'edit','--model','gpt-image-2.6-flare','--prompt','桌面异步修图','--image',str(paths[2]),
              '--quality','high','--size','2048x2048','--output-name','原图','--output-dir','.','--task-tag','actual-image-edit-001']
        def command(args):
            return ' '.join([args[0],*(x if x.startswith('--') or (i<=1 and x in ('video','generate','edit','speech')) else "'"+x+"'" for i,x in enumerate(args[1:]))])
        billfixture=billing_module['BillingFixture'](media_module['MP4'])
        billdir=workspace/'billing'
        billcmd=billing_module['generate_args'](tool,billdir,'bill-charged')
        plans=[('billing_catalog',[str(tool),'video','models'],None),('bill-charged',billcmd,None),('billing_cache',[str(tool),'video','resume','--task-tag','synthetic-bill-charged'],None),('bill-402',billing_module['generate_args'](tool,billdir,'bill-402'),None),('local_image_video',solo,None),('original_image_edit',edit,None),('url_only_video',url_only,None),('mixed_video',argv,None)]
        extensions=media_module['EXTENSIONS']
        installed_images=(skill.parent/'references/images.md').read_text(encoding='utf-8')
        assert 'nano-banana-3' in installed_images and "--background 'transparent'" in installed_images
        banana_calls=[]
        plans.append(('banana3_cutout',[str(tool),'edit','--model','nano-banana-3','--prompt','抠出主体',
            '--image',str(paths[2]),'--background','transparent','--output-dir',str(workspace),'--output-name','透明抠图','--task-tag','actual-banana3-001'],None))
        wav_data=pathlib.Path(args.audio).with_suffix('.wav').read_bytes()
        speech= speech_module['SpeechFixture'](args.audio,{'file':('nova','wav','audio/wav',wav_data)})
        speech_ref=(skill.parent/'references/speech.md').read_text(encoding='utf-8')
        assert all(item in speech_ref for item in (' speech --input ', '--input-file', '--voice', '--format', '`nova`', '`wav`', '不返回音色列表', '不是白名单', '不自动重发'))
        assert 'references/speech.md' in skill.read_text(encoding='utf-8')
        assert '旁白' in (home/'AGENTS.md').read_text(encoding='utf-8')
        text_file=workspace/'原文 带空格.txt'
        text_file.write_bytes(b'\xef\xbb\xbf'+speech_module['FILE_TEXT'].encode())
        audio_dir=workspace/'audio'
        def speech_args(*inputs, name='展览 旁白.mp3'):
            return [str(tool),'speech',*inputs,'--output-dir',str(audio_dir),'--output-name',name]
        plans.extend([
            ('speech_inline',speech_args('--input',speech_module['INLINE']),None),
            ('speech_file',speech_args('--input-file',str(text_file),'--voice','nova','--format','wav',name='展览 旁白.wav'),None),
            ('speech_failed',speech_args('--input',speech_module['FAIL'],name='失败旁白'),None),
        ])
        state['installed_rule_file_exists']=(home/'rules/usegoodai-imagines-tool.rules').is_file()
        assert state['installed_rule_file_exists']
        execution=(skill.parent/'references/execution.md').read_text(encoding='utf-8').split('```javascript\n',1)[1].split('\n```',1)[0]
        model=Model([(label,command(cmd),wd) for label,cmd,wd in plans],execution,workspace,fixture)
        save(status='installed_skill_checked')
        model_server=support['serve'](model)
        url=f'http://127.0.0.1:{model_server.server_port}/v1'
        (home/'config.toml').write_text('model_provider = "fixture"\nmodel = "gpt-6.1-terra"\ncheck_for_update_on_startup = false\n'
          '[model_providers.fixture]\nname = "Fixture"\nwire_api = "responses"\n'
          f'base_url = "{url}"\nrequires_openai_auth = false\n[desktop]\nlocaleOverride = "en-US"\n',encoding='utf-8')
        run([str(backend),'login','--with-api-key'],env=env,input='sk-fixture-not-a-real-key\n')
        ca,ctx=fixture_module['certificates'](work)
        network['impersonate_api']({'ca':ca},state)
        storage=fixture.start_storage(ctx)
        socket=__import__('socket')
        assert {ai[4][0] for ai in socket.getaddrinfo(fixture_module['HOST'],443,type=socket.SOCK_STREAM)}=={'127.0.0.1'}
        image=fixture_module['Fixture'](9)
        image_handler=image.handler()
        base_handler=fixture.handler()
        solo_task='video_'+'b'*32
        solo_count={'generate':0,'download':0}
        url_task='video_'+'c'*32
        url_count={'generate':0,'download':0}
        class AcceptanceMain(base_handler):
            respond=billing_module["BillingFixture"].handler(billfixture).respond
            # Dispatch only the explicit synthetic endpoints, using the original image
            # regression fixture for the existing edit and retry path.
            body=image_handler.body
            def do_GET(h):
                if h.path.startswith('/v1/images/'):
                    return image_handler.do_GET(h)
                if any(h.path.startswith('/v1/videos/'+task) for task in billfixture.tasks):
                    return billing_module['BillingFixture'].handler(billfixture).do_GET(h)
                if h.path=='/v1/models':
                    h.auth()
                    media_module['response'](h,200,billing_module['catalog']())
                    return
                if h.path=='/v1/videos/'+solo_task+'/content':
                    h.auth();solo_count['download']+=1
                    media_module['response'](h,200,media_module['MP4'],'video/mp4')
                    return
                if h.path=='/v1/videos/'+url_task+'/content':
                    h.auth();url_count['download']+=1
                    media_module['response'](h,200,media_module['MP4'],'video/mp4')
                    return
                super().do_GET()
            def do_POST(h):
                if h.path=='/v1/responses':
                    h.auth()
                    banana_calls.append(h.path)
                    return extensions['banana3_response'](h,True)
                if h.path=='/v1/audio/speech':
                    return speech.handle(h)
                if h.path.startswith('/v1/images/'):
                    return image_handler.do_POST(h)
                if h.path=='/v1/videos':
                    raw=h.read()
                    data=json.loads(raw)
                    if data.get('prompt','').startswith('bill-'):
                        h.rfile=io.BytesIO(raw)
                        return billing_module['BillingFixture'].handler(billfixture).do_POST(h)
                    if not (data.get('videos') or data.get('audios')):
                        h.auth()
                        if data.get('images')==['https://example.invalid/reference.png']:
                            url_count['generate']+=1
                            assert url_count['generate']==1 and fixture.counts['create']==0
                            media_module['response'](h,200,{'id':url_task,'status':'completed'})
                            return
                        solo_count['generate']+=1
                        assert data['images']==['data:image/png;base64,'+base64.b64encode(paths[2].read_bytes()).decode()]
                        assert solo_count['generate']==1 and fixture.counts['create']==0
                        media_module['response'](h,200,{'id':solo_task,'status':'completed'})
                        return
                    h.rfile=io.BytesIO(raw)
                super().do_POST()
        https=http.server.ThreadingHTTPServer(('127.0.0.1' if os.name=='nt' else '0.0.0.0',443),AcceptanceMain)
        https.socket=ctx.wrap_socket(https.socket,server_side=True)
        fixture_module['serve'](https)
        launch()
        save(status='desktop_started')
        input_number=0
        input_responses=queue.Queue()
        def fail_native_input(message):
            if input_worker is not None and input_worker.poll() is None:
                try: input_worker.kill()
                except OSError: pass
            raise NativeInputFailure(message)
        def read_input_reply(field):
            deadline=time.monotonic()+120
            while time.monotonic()<deadline:
                try: line=input_responses.get(timeout=max(0.01,deadline-time.monotonic()))
                except queue.Empty: break
                if line is None: fail_native_input('Native input helper exited before evidence')
                with (report/'windows-input-helper.log').open('a',encoding='utf-8') as log: log.write(line)
                try: reply=json.loads(line)
                except ValueError: continue
                if isinstance(reply,dict) and reply.get(field) is True: return reply
            fail_native_input('Timed out waiting for native input evidence')
        if os.name=='nt':
            # Keep the same native input process alive between menu actions;
            # initialization and teardown must not interrupt an open menu.
            input_worker=subprocess.Popen(['powershell','-NoProfile','-STA','-File',str(repo/'tests/windows-codex-input.ps1'),'-Evidence',str(report),'-ExpectedExecutable',str(app_executable),'-Serve'],
                stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                text=True,encoding='utf-8',errors='replace',bufsize=1,creationflags=subprocess.CREATE_NO_WINDOW)
            def collect_input_output():
                for line in input_worker.stdout: input_responses.put(line)
                input_responses.put(None)
            threading.Thread(target=collect_input_output,daemon=True).start()
            read_input_reply('codex_input_ready')
        def windows_input(mode,point=None,text=None,name=None):
            nonlocal input_number
            input_number+=1
            request={'mode':mode,'name':name or f'input-{input_number:02d}'}
            if point is not None:
                size=evaluate('JSON.stringify({width:innerWidth,height:innerHeight})')
                request.update(x=point['x']/size['width'],y=point['y']/size['height'])
            if text is not None:
                textfile=work/'synthetic-input.txt';textfile.write_text(text,encoding='utf-8');request['text_file']=str(textfile)
            try:
                input_worker.stdin.write(json.dumps(request)+'\n');input_worker.stdin.flush()
                reply=read_input_reply('codex_input_result')
            except (OSError,ValueError,IndexError,RuntimeError) as error:
                fail_native_input('Native input communication or evidence failed: '+str(error))
            if reply.get('name')!=request['name'] or reply.get('ok') is not True:
                fail_native_input('Native input did not confirm operation: '+str(reply))
        def click(point):
            if os.name=='nt':
                windows_input('click',point=point)
            else:
                cdp(*[('Input.dispatchMouseEvent',{'type':kind,'x':point['x'],'y':point['y'],'button':'left','clickCount':1})
                      for kind in ('mousePressed','mouseReleased')])
        onboarding=(repo/'tests/chinese-onboarding.js').read_text(encoding='utf-8').replace('What kind of work|','What kind of work|Which best describes your work|')
        if os.name=='nt':
            onboarding=onboarding.replace('let action = null;', 'let action = null, target = null;')
            onboarding=re.sub(r'\b(go|skip|input|label|next)\.click\(\)',r'target=\1',onboarding)
            onboarding=onboarding.replace('text: text.slice(0, 3500), action,', '''text: text.slice(0, 3500), action, point:target?(()=>{const e=target.labels?.[0]||target;const r=e.getBoundingClientRect();return r.width>0&&r.height>0?{x:r.left+r.width/2,y:r.top+r.height/2}:null;})():null,''')
        def ready():
            page=evaluate(onboarding)
            if os.name=='nt' and page.get('point') and not page.get('done'):click(page['point'])
            state['desktop']=page
            return page if page.get('done') else None
        # Fresh Windows App onboarding can take over two minutes including
        # ordinary system-input helpers; still require the actual main window.
        retry(ready,240 if os.name=='nt' else 130)
        save(status='desktop_main_window')
        request=(f'{PLACEHOLDER}：请先完成本地图片参考视频、原有本地图生图、链接参考视频、混合本地图/视频/音频参考视频的验收。'
                 f'然后把这段文字生成旁白并保存为 MP3：{speech_module["INLINE"]}；再用温暖女声朗读当前项目的原文带空格文本并保存为 WAV；'
                 '最后执行一次合成失败旁白，用测试接口。')
        ready_editor = """(() => {
          const editors=[...document.querySelectorAll('[role=textbox][contenteditable=true],textarea')].filter(e=>e.getClientRects().length);
          const editor=editors.at(-1); if(!editor) return 'null';
          const r=editor.getBoundingClientRect(); editor.focus();
          return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2,value:editor.value||editor.innerText||'',focused:editor===document.activeElement||editor.contains(document.activeElement)});
        })()"""
        def enter_prompt():
            editor=retry(lambda:evaluate(ready_editor),20)
            click(editor)
            if os.name=='nt':
                focused=evaluate(ready_editor)
                assert focused and focused['focused'], 'Actual composer did not receive system focus'
                windows_input('text',text=request)
            else:
                cdp(('Input.insertText',{'text':request}))
                visible=evaluate(ready_editor)
                if PLACEHOLDER not in visible['value']:
                    evaluate('JSON.stringify(document.execCommand("insertText",false,'+json.dumps(request)+'))')
            entered=evaluate(ready_editor)['value']
            assert PLACEHOLDER in entered, f'Desktop composer did not receive the prompt (length {len(entered)})'
        if os.name=='nt':
            ready_editor=ready_editor.replace(' editor.focus();', '''
          const hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
          if(!hit||!(hit===editor||editor.contains(hit)))return 'null';''')
        model_button_js=r'''(() => {
          const bs=[...document.querySelectorAll('button')].filter(e=>e.getClientRects().length&&!e.disabled);
          const b=bs.find(e=>/gpt-6\.1-terra|6\.1.*terra/i.test(e.innerText+' '+e.getAttribute('aria-label')));
          if(!b)return 'null';const r=b.getBoundingClientRect();
          const hit=document.elementFromPoint(r.left+r.width/2,r.top+r.height/2);
          if(!hit||!(b===hit||b.contains(hit)))return 'null';
          const parts=[];for(let e=b;e&&e!==document.body;e=e.parentElement){const tag=e.tagName.toLowerCase();const peers=[...e.parentElement.children].filter(x=>x.tagName===e.tagName);parts.unshift(tag+':nth-of-type('+(peers.indexOf(e)+1)+')');}
          return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2,text:b.innerText,path:'body>'+parts.join('>')});
        })()'''
        model_button=retry(stable_location(lambda:evaluate(model_button_js)),30)
        model_choices_js=r'''(() => {
          const trigger=document.querySelector(__TRIGGER__);
          return JSON.stringify([...document.querySelectorAll('[role=option],[role=menuitem],[role=menuitemradio],[role=menu] button,button,[role=button],span')].filter(e=>{
            if(e===trigger||trigger?.contains(e)||e.disabled)return false;
            const r=e.getBoundingClientRect(),x=r.left+r.width/2,y=r.top+r.height/2;
            if(r.width<=0||r.height<=0||x<0||y<0||x>=innerWidth||y>=innerHeight)return false;
            const hit=document.elementFromPoint(x,y);return hit&&(e===hit||e.contains(hit));
          }).map(e=>{const r=e.getBoundingClientRect();return {x:r.left+r.width/2,y:r.top+r.height/2,text:e.innerText,role:e.getAttribute('role'),area:r.width*r.height};}));
        })()'''
        model_choices_js=model_choices_js.replace('__TRIGGER__',json.dumps(model_button['path']))
        before_choices=evaluate(model_choices_js)
        state['model_picker_initial']=model_button
        click(model_button)
        state['model_picker_open_controls']=evaluate(model_choices_js)
        save(status='model_picker_opened')
        def new_model_option():
            items=evaluate(model_choices_js)
            choices=[e for e in items if e not in before_choices and re.search(r'gpt-6\.2-sol|6\.2.*sol',e['text'],re.I) and len(e['text'])<160]
            return min(choices,key=lambda e:e['area']) if choices else None
        if not new_model_option():
            # The official composer first opens effort settings; its current
            # model row opens the actual model submenu. Click the observed row.
            def model_submenu_row():
                rows=[e for e in evaluate(model_choices_js) if e not in before_choices and re.fullmatch(r'\s*(?:gpt-6\.1-terra|6\.1\s+Terra)\s*[>›]?\s*',e['text'],re.I)]
                return min(rows,key=lambda e:e['area']) if rows else None
            submenu=retry(stable_location(model_submenu_row),20)
            state['model_picker_submenu']=submenu
            click(submenu)
            state['model_picker_options']=evaluate(model_choices_js)
            save(status='model_submenu_opened')
        selected_model=retry(stable_location(new_model_option),20);click(selected_model)
        def selected_in_trigger():
            # The App rebuilds ancestors when the menu closes. Recheck the
            # actual composer button at its original screen position rather
            # than an nth-child path that may now refer to a different node.
            current=evaluate('''(() => {
              const hit=document.elementFromPoint(__X__,__Y__);
              const b=hit?.closest('button');
              if(!b||b.closest('[role=menu],[role=dialog],[role=menuitem],[role=menuitemradio],[role=option]'))return 'null';
              return JSON.stringify(b.innerText);
            })()'''.replace('__X__',str(model_button['x'])).replace('__Y__',str(model_button['y'])))
            return current if isinstance(current,str) and re.search(r'gpt-6\.2-sol|6\.2.*sol',current,re.I) else None
        selected_text=retry(selected_in_trigger,20)
        state['model_selection']={'initial':model_button,'new_option':selected_model,'selected_trigger_text':selected_text}
        save(status='model_selected_in_window')
        if os.name=='nt': windows_input('escape')
        enter_prompt()
        send_js="""(() => {
          const b=[...document.querySelectorAll('button[aria-label="Send"]')].find(e=>e.getClientRects().length&&!e.disabled);
          if(!b) return 'null'; const r=b.getBoundingClientRect();
          return JSON.stringify({x:r.left+r.width/2,y:r.top+r.height/2});
        })()"""
        send=retry(lambda:evaluate(send_js),20)
        click(send)
        if os.name == 'nt':
            time.sleep(3)
            page=snapshot()
            state['after_send_click']=page['text'][:1600]
            if 'Finishing Windows setup' in page['text'] or 'creating a sandbox' in page['text']:
                save(status='waiting_for_windows_sandbox_setup')
                def sandbox_ready():
                    page=snapshot()
                    state['sandbox_setup_page']=page['text'][:1600]
                    if not page['text'].strip() or 'Finishing Windows setup' in page['text'] or 'creating a sandbox' in page['text']:
                        return False
                    return page if model.models else evaluate(ready_editor)
                retry(sandbox_ready, 240)
                save(status='windows_sandbox_setup_finished')
                # The first click may open sandbox setup, then send the
                # pending draft automatically. Wait before handling it, and
                # resend only when the original unsent draft is still visible.
                if not model.models:
                    time.sleep(8)
                if not model.models:
                    editor=retry(lambda:evaluate(ready_editor),60)
                    if PLACEHOLDER in editor['value']:
                        click(retry(lambda:evaluate(send_js),20))
        save(status='desktop_task_submitted',prompt_inserted=True)
        def complete():
            page=snapshot()
            state['last_desktop']=page
            return page if ('素材验收结束：' in page['text'] or '权限验收结束：' in page['text']) else None
        page=retry(complete,240)
        assert model.prompt_seen and not model.error and len(model.results)==len(plans),model.error
        assert len(speech.posts)==3,speech.posts
        if os.name=='nt': windows_input('capture',name='desktop-results')
        else:
            initial_shot=cdp(('Page.captureScreenshot',{'format':'png'}))[0]
            (report/'desktop-results.png').write_bytes(base64.b64decode(initial_shot['data']))
        # Exercise a real second user message after the failed synchronous call;
        # the scripted assistant must report it without any additional command.
        request=f'{PLACEHOLDER}：{FOLLOWUP}，继续刚才没成功的旁白。'
        enter_prompt()
        click(retry(lambda:evaluate(send_js),20))
        retry(lambda: snapshot() if '继续验收结束：' in snapshot()['text'] else None,90)
        assert getattr(model,'followup_seen',False)
        speech.assert_modes(['inline','file','http_error'])
        parsed={}
        for item in model.results:
            label=item['label']
            if label=='billing_catalog':
                values=[v for v in results(item['result']) if v.get('catalog_status')]
                assert len(values)==1;billing_module['verify_catalog'](values[0]);parsed[label]=values[0]
                continue
            if label in ('bill-charged','billing_cache','bill-402'):
                values=[v for v in results(item['result']) if v.get('status') in ('completed','rejected')]
                assert len(values)==1,(label,item['result'][-1200:])
                billing_module['verify_result']('bill-charged' if label=='billing_cache' else label,values[0],media_module['MP4'])
                parsed[label]=values[0];continue
            if label.startswith('speech_'):
                envelopes=[v for v in results(item['result']) if 'exit_code' in v]
                assert envelopes and envelopes[-1]['exit_code'] is not None
                assert (envelopes[-1]['exit_code']!=0) == (label=='speech_failed'),item['result'][-1200:]
            if label=='speech_failed':
                errors=[v for v in results(item['result']) if v.get('ok') is False and v.get('request_sent') is True]
                errors=list({json.dumps(v,sort_keys=True):v for v in errors}.values())
                assert len(errors)==1 and 'HTTP 503' in errors[0]['error'] and 'output_file' not in errors[0],item['result'][-1200:]
                assert not list(audio_dir.glob('失败旁白*'))
                parsed[label]=errors[0]
                continue
            values=[v for v in results(item['result']) if v.get('ok') and v.get('output_file')]
            assert len(values)==1,(label,item['result'][-1200:])
            value=values[0];out=pathlib.Path(value['output_file'])
            assert out.is_file(),(label,str(out))
            if label in ('speech_inline','speech_file'):
                if label=='speech_inline':
                    evidence=speech_module['verify_audio'](out,speech)
                else:
                    assert out.read_bytes()==wav_data
                    evidence={'path':str(out),'bytes':out.stat().st_size,'sha256':support['digest'](out)}
                assert out.parent==audio_dir
                assert out.name==('展览 旁白.mp3' if label=='speech_inline' else '展览 旁白.wav')
                parsed[label]=evidence
                continue
            if label=='banana3_cutout':
                assert banana_calls==['/v1/responses'] and value['output_count']==1
                assert out==workspace/'透明抠图.png' and out.read_bytes()==extensions['transparent_fixture']()
            elif label=='original_image_edit':
                assert value['task_ids']==[fixture_module['TASK']] and value['output_count']==1
                assert out.read_bytes()==image.download
            else:
                assert value['status']=='completed' and out.read_bytes()==media_module['MP4']
            parsed[label]={'output_sha256':support['digest'](out),'bytes':out.stat().st_size}
        assert not billfixture.errors,billfixture.errors
        assert len(billfixture.requests)==5,billfixture.requests
        assert sum(method=='POST' for method,path in billfixture.requests)==2,billfixture.requests
        assert billfixture.polls=={next(iter(billfixture.tasks)):2},billfixture.polls
        assert parsed['billing_cache']==parsed['bill-charged']
        state['billing_requests']=billfixture.requests
        assert solo_count=={'generate':1,'download':1},solo_count
        assert url_count=={'generate':1,'download':1},url_count
        assert image.posts==[{'route':'/v1/images/edits/async','multipart':True,'has_image':True,'correct_key':True}],image.posts
        assert len(image.downloads)==2,image.downloads
        assert fixture.counts=={'create':1,'complete':3,'put':3,'generate':1,'download':1},fixture.counts
        assert fixture.attempts==[1,2],fixture.attempts
        assert any('[参考素材上传]' in output for output in model.outputs),model.outputs[-2:]

        assert text_file.read_bytes()==b'\xef\xbb\xbf'+speech_module['FILE_TEXT'].encode()
        assert len(list(audio_dir.iterdir()))==2
        audio_path=pathlib.Path(parsed['speech_inline']['path'])
        shutil.copyfile(audio_path,report/'synthetic-output.mp3')
        shutil.copyfile(pathlib.Path(parsed['speech_file']['path']),report/'synthetic-output.wav')
        save(status='desktop_invocations_verified',speech_posts=speech.posts,followup_no_post=True,verified_outputs=parsed,
             solo_counts=solo_count,url_counts=url_count,image_posts=image.posts,image_downloads=image.downloads,
             requests_counts=fixture.counts,put_attempts=fixture.attempts)
        player=speech_module['playback'](audio_path)
        save(status='speech_playback_checked',speech_posts=speech.posts,playback=player,followup_no_post=True,verified_outputs=parsed)
        assert player.get('opened') and player.get('playing'),player
        if os.name=='nt': windows_input('capture',name='desktop')
        else:
            shot=cdp(('Page.captureScreenshot',{'format':'png'}))[0]
            (report/'desktop.png').write_bytes(__import__('base64').b64decode(shot['data']))
        save(status='passed',verified_outputs=parsed,solo_counts=solo_count,url_counts=url_count,image_posts=image.posts,image_downloads=image.downloads,model_calls=model.models,request_shapes=model.request_shapes,
             host_mode=model.mode,background_model_calls=model.background_models,command_results=model.results,
             requests=fixture.requests,requests_counts=fixture.counts,put_attempts=fixture.attempts,
             speech_posts=speech.posts,playback=player,followup_no_post=True,
             scope='Actual official Codex desktop; scripted foreground model, synthetic endpoints only, 4 image/video + 3 speech native invocations (MP3 default and explicit Nova WAV), no extra POST after followup; bytes and OS playback checked')
    except BaseException as error:
        try:
            shot=cdp(('Page.captureScreenshot',{'format':'png'}))[0]
            (report/'desktop-failure.png').write_bytes(__import__('base64').b64decode(shot['data']))
        except (OSError, ValueError, IndexError, RuntimeError):
            pass
        save(status='failed',error=str(error)[-1500:],model_calls=model.models if 'model' in locals() else [],tool_outputs=model.outputs[-3:] if 'model' in locals() else [],request_shapes=model.request_shapes if 'model' in locals() else [],requests=fixture.requests if fixture else [],command_results=model.results if 'model' in locals() else [],background_model_calls=model.background_models if 'model' in locals() else [])
        raise
    finally:
        if input_worker is not None:
            try: input_worker.stdin.close()
            except OSError: pass
            try: input_worker.wait(timeout=10)
            except subprocess.TimeoutExpired:
                input_worker.kill()
                input_worker.wait(timeout=10)


if __name__=='__main__':
    main()
