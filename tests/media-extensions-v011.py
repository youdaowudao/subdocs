#!/usr/bin/env python3
"""Frozen native candidate acceptance using only synthetic responses, no production generation."""
import struct, zlib, base64, hashlib, http.server, json, os, pathlib, runpy, subprocess
from email import policy
from email.parser import BytesParser

F=runpy.run_path(str(pathlib.Path(__file__).with_name('async-fixture.py')))
PNG=F['png']()
IMAGE_DATA='data:image/png;base64,'+base64.b64encode(PNG).decode()
OMNI_IDS=('gemini-omni-1.2-flash','gemini-omni-1.2-flash-v2v','omni-fast-v2v')
TASK='video_'+'d'*32

def transparent_fixture():
    def chunk(kind, data):
        return struct.pack('>I',len(data))+kind+data+struct.pack('>I', zlib.crc32(kind+data))
    return (bytes.fromhex('89504e470d0a1a0a')+chunk(b'IHDR',struct.pack('>2I5B',2,1,8,6,0,0,0))
            +chunk(b'IDAT',zlib.compress(bytes.fromhex('00ff0000ff00000000')))+chunk(b'IEND',b''))

def banana3_response(h, edit):
    body=json.loads(h.rfile.read(int(h.headers['Content-Length'])))
    content=[{'type':'input_text','text':'抠出主体' if edit else '生成杯子'}]
    fmt={'type':'image','mime_type':'image/png','aspect_ratio':'1:1','image_size':'1K'}
    if edit:
        content.append({'type':'input_image','image_url':IMAGE_DATA})
        fmt['background']='transparent'
    assert body=={'model':'nano-banana-3','stream':False,'input':[{'role':'user','content':content}],'response_format':fmt}
    data=base64.b64encode(transparent_fixture() if edit else PNG).decode()
    response(h,{'object':'response','status':'completed','output':[{'type':'message','content':[{'type':'output_text','text':'![image](data:image/png;base64,'+data+')'}]}]})

def banana_response(h, text, references):
    b=json.loads(h.rfile.read(int(h.headers['Content-Length'])))
    assert b=={'model':'nano-banana-2.1','input':[{'role':'user','content':[{'type':'input_text','text':text}]+[{'type':'input_image','image_url':IMAGE_DATA} for _ in range(references)]}], 'stream':False,'response_format':{'type':'image','mime_type':'image/png','aspect_ratio':'9:21','image_size':'512'}},b
    response(h,{'object':'response','status':'completed','output':[{'type':'message','content':[{'type':'output_text','text':'![image]('+IMAGE_DATA+')'}]}]})

def response(h,value,mime='application/json'):
    data=json.dumps(value).encode() if isinstance(value,dict) else value
    h.send_response(200);h.send_header('Content-Type',mime);h.send_header('Content-Length',str(len(data)));h.end_headers();h.wfile.write(data)

def catalog():
    rows=[]
    for i,name in enumerate(OMNI_IDS):
        count=0 if i==0 else 1
        row={'id':name,'object':'model','video':{'protocol':'openai_video_relay','operations':['create','status','download'],'max_create_body_bytes':67108864,'combinations':[{'resolution':'720p','seconds':{'min':3,'max':15},'references':{'max_images':0,'max_audios':0,'max_videos':count,'max_total':count,'min_videos':count,'allow_first_frame':False,'allow_last_frame':False,'allow_image_base64':False,'allow_audio_only':False,'require_image_or_video':False},'price':{'unit':'per_item' if i==2 else 'per_output_second','amount':0.123}}]}}
        rows.append(row)
    return {'object':'list','data':rows}

def extensions_native(tool,env,work,ctx,audio,mp4):
    work.mkdir();ref=work/'中文参考.png';ref.write_bytes(PNG);ref2=work/'第二参考.png';ref2.write_bytes(PNG)
    output=work/'结果';state={'expected':None,'requests':[]};results={};errors=[]
    audio=pathlib.Path(audio)
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self,*args):pass
        def handle_expected(self):
            expected=state['expected']; state['requests'].append({'method':self.command,'path':self.path,'mode':expected[0] if expected else 'unexpected'})
            try:
                assert expected and self.headers['Authorization']=='Bearer '+F['FAKE_KEY']
                mode=expected[0]
                if mode=='speech':
                    voice,fmt,mime=expected[1:]; assert self.command=='POST' and self.path=='/v1/audio/speech'
                    assert json.loads(self.rfile.read(int(self.headers['Content-Length'])))=={'model':'muse-tts','input':'合成新音色','voice':voice,'response_format':fmt}
                    response(self,audio.with_suffix('.'+fmt).read_bytes(),mime)
                elif mode=='banana3':
                    assert self.command=='POST' and self.path=='/v1/responses'
                    banana3_response(self,expected[1])
                elif mode=='banana':
                    assert self.command=='POST' and self.path=='/v1/responses';banana_response(self,'合成香蕉',expected[1])
                elif mode=='grok':
                    assert self.command=='POST' and self.path=='/v1/images/generations'
                    assert json.loads(self.rfile.read(int(self.headers['Content-Length'])))=={'model':'grok-imagine-image-2.0','prompt':'合成图像','n':1,'response_format':'b64_json','size':'4K','aspect_ratio':'3:4','quality':'high'}
                    response(self,{'data':[{'b64_json':base64.b64encode(PNG).decode()}]})
                elif mode=='grok_edit':
                    assert self.command=='POST' and self.path=='/v1/images/edits';body=self.rfile.read(int(self.headers['Content-Length']))
                    message=BytesParser(policy=policy.default).parsebytes(('Content-Type: '+self.headers['Content-Type']+'\r\n\r\n').encode()+body)
                    fields={};files=[]
                    for part in message.iter_parts():
                        name=part.get_param('name',header='Content-Disposition');data=part.get_payload(decode=True)
                        if part.get_filename(): files.append((name,data))
                        else: fields[name]=data.decode()
                    assert fields=={'model':'grok-imagine-image-2.0','prompt':'合成编辑','n':'1','response_format':'b64_json'} and files==[('image[]',PNG),('image[]',PNG)]
                    response(self,{'data':[{'b64_json':base64.b64encode(PNG).decode()}]})
                elif mode=='omni_catalog':
                    assert self.command=='GET' and self.path=='/v1/models';response(self,catalog())
                elif mode=='omni_video':
                    if self.command=='POST':
                        assert self.path=='/v1/videos';data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
                        assert data['model']==OMNI_IDS[1] and data['videos']==['https://fixture.invalid/source.mp4'] and not any(data.get(k) for k in ('images','audios','first_frame','last_frame'))
                        response(self,{'id':TASK,'status':'completed'})
                    else:
                        assert self.path=='/v1/videos/'+TASK+'/content';response(self,mp4,'video/mp4')
                else: raise AssertionError('unknown mode')
            except BaseException as e:
                errors.append(str(e));self.send_error(400)
        do_GET=handle_expected;do_POST=handle_expected
    proxy=F['Proxy'](('127.0.0.1',0),F['Connect']);proxy.handler,proxy.context=Handler,ctx;F['serve'](proxy)
    env=dict(env,HTTPS_PROXY=f'http://127.0.0.1:{proxy.server_address[1]}')
    try:
        def call(name,expect,cmd,expected_bytes=None,suffix=None,num=1):
            state['expected']=expect;before=len(state['requests'])
            r=subprocess.run([str(tool),*map(str,cmd)],env=env,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=120)
            assert r.returncode==0 and not errors,(name,r.stderr[-1500:],errors)
            result=json.loads(r.stdout);assert result['ok'] is True,(name,result)
            assert len(state['requests'])==before+num,(name,state['requests'][before:])
            if expected_bytes is not None:
                path=pathlib.Path(result['output_file']);assert path.suffix==suffix and path.read_bytes()==expected_bytes
                results[name]={'bytes':path.stat().st_size,'sha256':hashlib.sha256(expected_bytes).hexdigest(),'num_requests':num}
            else: results[name]=result
            return result
        for voice,fmt,mime in [('provider:FutureVoice_17','mp3','audio/mpeg'),('nova','wav','audio/wav'),('echo','opus','audio/ogg'),('fable','pcm','audio/pcm')]:
            call('speech_'+fmt,('speech',voice,fmt,mime),['speech','--input','合成新音色','--voice',voice,'--format',fmt,'--output-dir',output,'--output-name','结果.'+fmt],audio.with_suffix('.'+fmt).read_bytes(),'.'+fmt)
        banana=['--model','nano-banana-2.1','--prompt','合成香蕉','--resolution','512','--aspect-ratio','9:21','--output-dir',output]
        call('banana_generate',('banana',0),['generate',*banana],PNG,'.png')
        call('banana_edit',('banana',1),['edit',*banana,'--image',ref],PNG,'.png')
        banana3=['--model','nano-banana-3','--output-dir',output]
        before=len(state['requests'])
        rejected=subprocess.run([str(tool),'generate',*map(str,banana3),'--prompt','无原图透明贴纸','--background','transparent'],env=env,capture_output=True,timeout=30)
        assert rejected.returncode!=0 and '请提供原图' in json.loads(rejected.stderr)['diagnostic']
        assert len(state['requests'])==before
        results['banana3_no_source']={'num_requests':0}
        base=call('banana3_generate',('banana3',False),['generate',*banana3,'--prompt','生成杯子'],PNG,'.png')
        call('banana3_cutout',('banana3',True),['edit',*banana3,'--image',base['output_file'],'--prompt','抠出主体','--background','transparent'],transparent_fixture(),'.png')
        call('grok_generate',('grok',),['generate','--sync','--model','grok-imagine-image-2.0','--prompt','合成图像','--resolution','4k','--aspect-ratio','3:4','--quality','high','--output-dir',output],PNG,'.png')
        call('grok_edit',('grok_edit',),['edit','--sync','--model','grok-imagine-image-2.0','--prompt','合成编辑','--image',ref,'--image',ref2,'--output-dir',output],PNG,'.png')
        models=call('omni_catalog',('omni_catalog',),['video','models']);assert models['catalog_status']=='available' and {m['id'] for m in models['models']}==set(OMNI_IDS) and all(m['tool_supported'] for m in models['models'])
        call('omni_edit',('omni_video',),['video','generate','--model',OMNI_IDS[1],'--protocol','openai_video_relay','--prompt','合成视频编辑','--seconds','5','--resolution','720p','--video','https://fixture.invalid/source.mp4','--task-tag','omni-fixture-edit-0001','--output-dir',output],mp4,'.mp4',num=2)
        return {'results':results,'requests':state['requests'],'production_network_used':False,'voice_catalog_not_queried':True}
    finally:proxy.shutdown();proxy.server_close()
