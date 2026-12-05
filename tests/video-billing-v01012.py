#!/usr/bin/env python3
"""Installed candidate billing acceptance, synthetic values and local TLS only."""
import hashlib, http.server, json, pathlib, runpy, subprocess

HERE=pathlib.Path(__file__).parent
F=runpy.run_path(str(HERE/'async-fixture.py'))

def billing(state='charged',basis='reference_seconds'):
    return {'state':state,'maximum_amount':'4.92000000',
        'charged_amount':'4.14000001' if state=='charged' else ('0.00000000' if state=='refunded' else None),
        'refunded_amount':'0.77999999' if state=='charged' else ('4.92000000' if state=='refunded' else None),
        'basis':basis if state=='charged' else None,
        'reference_seconds':'3.000000038461538461' if state=='charged' and basis=='reference_seconds' else None,
        'untrusted':'must-not-leak'}

def catalog():
    rows=[]
    for i,(mode,price,limits) in enumerate([
        (None,{'unit':'per_item','amount':1.95},{}),
        ('reference_seconds',{'unit':'per_output_second','amount':0.56,'reference_price_per_second':0.26},{'video_total_max_seconds':30,'video_max_seconds':5,'video_total_le_output':True}),
        ('reference_seconds',{'unit':'per_item','amount':0,'reference_price_per_second':0},{'video_total_le_output':True}),
        ('future',{'unit':'per_item','amount':1,'reference_price_per_second':0.26},{'video_total_le_output':True}),
        ('reference_seconds',{'unit':'per_item','amount':1,'reference_price_per_second':0.26},{}),
    ]):
        if mode is not None:price['reference_billing_mode']=mode
        refs={'min_videos':1,'max_videos':3,'max_total':4,'upstream_duration_limits':limits}
        rows.append({'id':f'synthetic-billing-{i}','video':{'protocol':'openai_video_relay','operations':['create','status','download'],'combinations':[{'resolution':'720p','seconds':{'min':4,'max':15},'references':refs,'price':price}]}})
    return {'data':rows}

class BillingFixture:
    def __init__(self,mp4):
        self.mp4=mp4;self.requests=[];self.tasks={};self.polls={};self.errors=[]
    def handler(self):
        fixture=self
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self,*a):pass
            def respond(self,status,value,mime='application/json'):
                data=json.dumps(value).encode() if isinstance(value,dict) else value
                self.send_response(status);self.send_header('Content-Type',mime);self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
            def handle_request(self):
                try:
                    assert self.headers.get('Authorization')=='Bearer '+F['FAKE_KEY']
                    fixture.requests.append((self.command,self.path))
                    if self.command=='GET' and self.path=='/v1/models':
                        self.respond(200,catalog());return
                    if self.command=='POST' and self.path=='/v1/videos':
                        data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
                        mode=data['prompt'];assert mode in ('bill-charged','bill-refunded','bill-old','bill-malformed','bill-402'),data
                        assert mode not in fixture.tasks.values(),'duplicate billable submit'
                        if mode=='bill-402':
                            self.respond(402,{'error':{'type':'insufficient_balance','message':'must-not-leak','billing_detail':{'required_amount':'4.92000000','base_amount':'3.36000000','reference_max_amount':'1.56000000','available_balance':'-5.00000000','shortfall':'9.92000000','private':'must-not-leak'}}});return
                        task='video_'+hashlib.sha256(mode.encode()).hexdigest()[:32]
                        fixture.tasks[task]=mode;fixture.polls[task]=0
                        value={'id':task,'status':'completed'}
                        if mode=='bill-charged': value.update(status='queued',billing=billing('held'))
                        if mode=='bill-refunded':value.update(status='failed',billing=billing('refunded'))
                        if mode=='bill-malformed':value['billing']={'state':'future','maximum_amount':'0.00000000','private':'must-not-leak'}
                        self.respond(200,value);return
                    parts=self.path.split('/');task=parts[3]
                    assert self.command=='GET' and task in fixture.tasks
                    if self.path.endswith('/content'):
                        assert fixture.tasks[task]!='bill-refunded'
                        if fixture.tasks[task]=='bill-charged':assert fixture.polls[task]==2,'premature download'
                        self.respond(200,fixture.mp4,'video/mp4');return
                    assert self.path=='/v1/videos/'+task and fixture.tasks[task]=='bill-charged'
                    fixture.polls[task]+=1
                    state='reconciling' if fixture.polls[task]==1 else 'charged'
                    self.respond(200,{'id':task,'status':'in_progress' if state=='reconciling' else 'completed','billing':billing(state)})
                except BaseException as e:
                    fixture.errors.append(repr(e));self.respond(500,{'error':{'message':'synthetic fixture assertion'}})
            do_GET=handle_request
            do_POST=handle_request
        return Handler

def generate_args(tool,work,mode):
    return [str(x) for x in [tool,'video','generate','--protocol','openai_video_relay','--model','synthetic-billing-1','--prompt',mode,'--seconds','6','--resolution','720p','--video','https://example.invalid/reference.mp4','--task-tag','synthetic-'+mode,'--output-dir',work,'--output-name',mode,'--wait','30s']]

def verify_catalog(value):
    assert value['catalog_status']=='partial'
    assert [r['tool_supported'] for r in value['models']]==[True,True,True,False,False]
    assert [r['video'] for r in value['models']]==[r['video'] for r in catalog()['data']]

def verify_result(mode,value,mp4):
    assert 'must-not-leak' not in json.dumps(value)
    if mode=='bill-402':
        assert value['status']=='rejected' and not value['ok']
        assert value['billing_detail']=={'required_amount':'4.92000000','base_amount':'3.36000000','reference_max_amount':'1.56000000','available_balance':'-5.00000000','shortfall':'9.92000000'}
    elif mode=='bill-refunded':
        assert value['status']=='failed' and not value['ok'] and 'output_file' not in value
        b=value['billing'];assert b['state']=='refunded' and b['charged_amount']=='0.00000000' and b['refunded_amount']=='4.92000000' and b['reference_seconds'] is None
    else:
        assert value['ok'] and value['status']=='completed' and pathlib.Path(value['output_file']).read_bytes()==mp4
        if mode=='bill-charged':
            b=value['billing'];assert b=={k:v for k,v in billing().items() if k!='untrusted'},b
        else:assert 'billing' not in value

def native_billing(tool,env,work,ctx,mp4):
    work.mkdir();fixture=BillingFixture(mp4)
    proxy=F['Proxy'](('127.0.0.1',0),F['Connect']);proxy.handler=fixture.handler();proxy.context=ctx;F['serve'](proxy)
    scoped=dict(env,HTTPS_PROXY=f'http://127.0.0.1:{proxy.server_address[1]}')
    def call(args,ok=True):
        result=subprocess.run([str(x) for x in args],env=scoped,text=True,encoding='utf-8',errors='replace',capture_output=True,timeout=120)
        assert (result.returncode==0)==ok,(result.returncode,result.stderr)
        return json.loads(result.stdout) if ok else None
    evidence={}
    try:
        value=call([tool,'video','models']);verify_catalog(value);assert fixture.requests==[('GET','/v1/models')]
        for mode in ('bill-charged','bill-refunded','bill-old','bill-malformed','bill-402'):
            args=generate_args(tool,work,mode);value=call(args);verify_result(mode,value,mp4);evidence[mode]=value
            before=list(fixture.requests);call(args,ok=False);assert fixture.requests==before,'repeated submission'
            if mode in ('bill-charged','bill-old','bill-malformed'):
                recovered=call([tool,'video','resume','--task-tag','synthetic-'+mode]);assert recovered==value and fixture.requests==before,'cached request or billing changed'
        assert not fixture.errors,fixture.errors
        assert len(fixture.requests)==11 and sum(path=='/v1/models' for method,path in fixture.requests)==1,fixture.requests
        assert sum(m=='POST' for m,p in fixture.requests)==5,fixture.requests
        assert sum(p.endswith('/content') for m,p in fixture.requests)==3
        assert sum(m=='GET' and p.startswith('/v1/videos/') and not p.endswith('/content') for m,p in fixture.requests)==2
        return {'status':'pass','requests':fixture.requests,'outputs':evidence,'no_duplicate_submit':True,'cache_no_requests':True,'reconciling_before_download':True}
    finally:proxy.shutdown();proxy.server_close()
