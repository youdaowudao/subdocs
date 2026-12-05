#!/usr/bin/env python3
"""Real installed native client, entirely synthetic main site and separate TLS storage."""
import argparse, base64, contextlib, datetime as dt, hashlib, http.server, json, os, pathlib, platform, runpy, shutil, struct, subprocess, tempfile, threading

EXTENSIONS=runpy.run_path(str(pathlib.Path(__file__).with_name("media-extensions-v011.py")))
BILLING=runpy.run_path(str(pathlib.Path(__file__).with_name('video-billing-v01012.py')))
SPEECH=runpy.run_path(str(pathlib.Path(__file__).with_name("speech-fixture.py")))
F=runpy.run_path(str(pathlib.Path(__file__).with_name("async-fixture.py")))
trust=runpy.run_path(str(pathlib.Path(__file__).with_name("video-catalog-v0106.py")))["fixture_trust"]
KEY=F["FAKE_KEY"]
BATCH="efd169c2-cf2b-4be6-938d-7b564e76c892"
IDS=["a0cc4ea0-2320-4323-9929-000000000001","a0cc4ea0-2320-4323-9929-000000000002"]
TASK="video_"+"a"*32
def box(tag,data): return struct.pack(">I",len(data)+8)+tag.encode()+data
MP4=box("ftyp",b"isom0000isom")+box("mdat",b"synthetic")+box("moov",box("trak",box("mdia",box("hdlr",b"\0"*8+b"vide"))))
WAV=b"RIFF"+struct.pack("<I",12)+b"WAVEdata"+b"\0"*4
MIMES=["video/mp4","audio/wav"]
def sha(p):
    with p.open("rb") as f: return hashlib.file_digest(f,"sha256").hexdigest()
def invoke(args,env,**kw):
    return subprocess.run([str(a) for a in args],env=env,text=True,encoding="utf-8",errors="replace",capture_output=True,timeout=120,**kw)
def inputs(work,large=False):
    work.mkdir(parents=True,exist_ok=True)
    v=work/"中文 参考.mp4";a=work/"中文 音频.wav";p=work/"中文 图.png"
    v.write_bytes(MP4);a.write_bytes(WAV);p.write_bytes(F["png"]())
    if large:
        with v.open("r+b") as f: f.truncate(50<<20)
    return [v,a,p]
def args_for(tool,work,paths,tag):
    v,a,p=paths
    return [str(x) for x in [tool,"video","generate","--protocol","openai_video_relay","--model","fixture-model","--prompt","synthetic","--seconds","6","--resolution","720p","--task-tag",tag,"--output-dir",work/"成片","--output-name","结果 视频","--video",v,"--audio",a,"--audio","https://example.invalid/reference.wav","--image",p,"--allow-inline-image","--max-reference-images","1","--max-reference-videos","1","--max-reference-audios","2","--max-reference-total","4","--inline-image-max-bytes","8192","--inline-image-total-max-bytes","8192","--max-create-body-bytes","65536"]]
def response(h,status,value,ctype="application/json"):
    data=json.dumps(value).encode() if ctype=="application/json" else value
    h.send_response(status);h.send_header("Content-Type",ctype);h.send_header("Content-Length",str(len(data)));h.end_headers();h.wfile.write(data)
class Base(http.server.BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def read(self):return self.rfile.read(int(self.headers["Content-Length"]))
class MediaFixture:
    def __init__(self,paths,mode="normal"):
        self.paths=paths; self.mode=mode
        self.sizes=[p.stat().st_size for p in paths[:2]]
        self.digests=[sha(p) for p in paths[:2]]
        self.counts={k:0 for k in ["create","complete","put","generate","download"]}
        self.stored=set();self.confirmed=set();self.renewed=set();self.attempts=[0,0];self.client_batch_id=None;self.requests=[]
        now=dt.datetime.now(dt.timezone.utc)
        self.now=now
        self.dates={"upload_before":(now+dt.timedelta(hours=16)).isoformat(),"read_until":(now+dt.timedelta(hours=24)).isoformat()}
    def state(self,selected=None):
        selected=IDS if selected is None else selected
        ready=len(self.confirmed)==2
        rows=[]
        for i,uid in enumerate(IDS):
            row={"upload_id":uid,"index":i+1,"state":"confirmed" if uid in self.confirmed else "pending"}
            if ready:
                row["get_url"]=self.address+"/"+uid+"?read=one%2Ftwo"
            elif uid not in self.confirmed and uid in selected and (self.mode!="expired" or i!=0 or uid in self.renewed):
                row["put"]={"method":"PUT","url":self.address+"/"+uid+"?signature=one%2Ftwo","headers":{"Content-Type":MIMES[i],"If-None-Match":"*"},"expires_at":(self.now+dt.timedelta(minutes=15)).isoformat()}
            rows.append(row)
        return {"batch_id":BATCH,"state":"ready" if ready else "pending","files":rows,**self.dates}
    def storage_handler(self):
        state=self
        class Storage(Base):
            def do_PUT(h):
                assert h.headers.get("Authorization") is None and h.headers.get("Cookie") is None
                assert h.headers["If-None-Match"]=="*"
                uri,q=h.path.split("?");assert q=="signature=one%2Ftwo"
                i=IDS.index(uri[1:]);uid=IDS[i]
                assert h.headers["Content-Type"]==MIMES[i] and int(h.headers["Content-Length"])==state.sizes[i]
                remain=state.sizes[i];digest=hashlib.sha256()
                while remain:
                    chunk=h.rfile.read(min(remain,1<<20));assert chunk
                    digest.update(chunk);remain-=len(chunk)
                assert digest.hexdigest()==state.digests[i]
                state.counts["put"]+=1;state.attempts[i]+=1
                assert uid not in state.stored,"confirmed/stored object retransmitted"
                if state.mode=="retry" and i==0 and state.attempts[i]==1:
                    state.stored.add(uid)
                    response(h,503,b"","application/octet-stream");return
                if (state.mode=="retry" and i==1 and state.attempts[i]==1) or (state.mode=="exhausted" and i==1):
                    response(h,503,b"","application/octet-stream");return
                state.stored.add(uid)
                response(h,200,b"","application/octet-stream")
        return Storage
    def handler(self):
        state=self
        class Main(Base):
            def auth(h):
                assert h.headers["Authorization"]=="Bearer "+KEY
                state.requests.append({"method":h.command,"path":h.path})
            def do_POST(h):
                h.auth();data=json.loads(h.read())
                if h.path=="/v1/media/uploads":
                    state.counts["create"]+=1
                    assert len(data["client_batch_id"])==64
                    assert state.client_batch_id in (None,data["client_batch_id"])
                    state.client_batch_id=data["client_batch_id"]
                    assert data["files"]==[{"size_bytes":n,"content_type":c} for n,c in zip(state.sizes,MIMES)]
                    response(h,200,state.state())
                elif h.path=="/v1/media/uploads/"+BATCH+"/complete":
                    state.counts["complete"]+=1
                    selected=data.get("upload_ids",IDS); renew=data.get("renew_upload_ids",[])
                    assert set(renew)<=set(selected) and set(selected)<=set(IDS)
                    state.renewed.update(renew);state.confirmed.update(set(selected)&state.stored)
                    response(h,200,state.state(selected))
                elif h.path=="/v1/videos":
                    state.counts["generate"]+=1
                    assert len(state.confirmed)==2 and state.counts["generate"]==1
                    assert data["videos"]==[state.address+"/"+IDS[0]+"?read=one%2Ftwo"]
                    assert data["audios"]==[state.address+"/"+IDS[1]+"?read=one%2Ftwo","https://example.invalid/reference.wav"]
                    assert data["images"]==["data:image/png;base64,"+base64.b64encode(state.paths[2].read_bytes()).decode()]
                    response(h,200,{"id":TASK,"status":"completed"})
                else: raise AssertionError("unexpected local fixture POST")
            def do_GET(h):
                h.auth();assert h.path=="/v1/videos/"+TASK+"/content"
                state.counts["download"]+=1;response(h,200,MP4,"video/mp4")
        return Main
    def start_storage(self,ctx):
        server=http.server.ThreadingHTTPServer(("127.0.0.1",0),self.storage_handler())
        server.socket=ctx.wrap_socket(server.socket,server_side=True);F["serve"](server)
        self.address=f"https://localhost:{server.server_address[1]}"
        return server

def verify(result,fixture,home,tag,paths):
    assert result.returncode==0,(result.stdout[-500:],result.stderr[-500:])
    val=json.loads(result.stdout)
    assert val["ok"] and val["status"]=="completed" and pathlib.Path(val["output_file"]).read_bytes()==MP4,val
    assert fixture.counts["generate"]==fixture.counts["download"]==1
    assert "[参考素材上传]" in result.stderr
    journal=(home/"usegoodai-video-tasks"/(tag+".json")).read_text(encoding="utf-8")
    assert all(item not in journal+result.stdout+result.stderr for item in [KEY,"signature=one","read=one",str(paths[0]),str(paths[1])])
    return val

def native_setup(previous,tool,home,env,work):
    for label,binary in (("old",previous),("candidate",tool)):
        copy=work/(label+binary.suffix);shutil.copyfile(binary,copy);copy.chmod(0o700)
        result=invoke([copy,"install"],env,input="\n")
        assert result.returncode==0,result.stderr[-500:]
        key=home/"tools/usegoodai-imagines-tool/api-key"
        if label=="old":
            key.write_text(KEY+"\n",encoding="utf-8");key.chmod(0o600)
        else:assert key.read_text(encoding="utf-8").strip()==KEY
    installed=home/"tools/usegoodai-imagines-tool"/("usegoodai-imagines-tool.exe" if os.name=="nt" else "usegoodai-imagines-tool")
    assert sha(installed)==sha(tool) and invoke([installed,"version"],env).stdout.strip()=="0.10.12"
    skill=(home/"skills/usegoodai-image-video/references/video.md").read_text(encoding="utf-8")
    assert "本机视频完整路径" in skill and "自动重试一次" in skill
    assert all(flag in skill for flag in ("--allow-inline-image","--inline-image-max-bytes","--inline-image-total-max-bytes"))
    assert all(flag not in skill for flag in ("--allow-image-base64","--image-base64-max-bytes","--base64-total-max-bytes"))
    return installed

def main():
    p=argparse.ArgumentParser();p.add_argument("--tool",required=True,type=pathlib.Path);p.add_argument("--previous",required=True,type=pathlib.Path);p.add_argument("--output",required=True,type=pathlib.Path);p.add_argument("--audio",required=True,type=pathlib.Path)
    a=p.parse_args(); a.output.mkdir(parents=True,exist_ok=True)
    report={"platform":platform.platform(),"machine":platform.machine(),"version":"0.10.12","candidate_sha256":sha(a.tool),"scenarios":{},"production_network_used":False}
    def save(): (a.output/"report.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    try:
        with tempfile.TemporaryDirectory(dir=a.output) as temp:
            work=pathlib.Path(temp);ca,ctx=F["certificates"](work)
            with trust(ca):
                env={k:v for k,v in os.environ.items() if k.lower() not in {"http_proxy","https_proxy","all_proxy","no_proxy","codex_home","openai_api_key","codex_api_key","anthropic_api_key","openai_base_url"}}
                home=work/"配置 空格";env.update(CODEX_HOME=str(home),SSL_CERT_FILE=str(ca),NO_PROXY="localhost,127.0.0.1")
                tool=native_setup(a.previous,a.tool,home,env,work);report["upgrade_and_skill"]=True
                speech_skill=(home/"skills/usegoodai-image-video/references/speech.md").read_text(encoding="utf-8")
                assert "{{USEGOODAI_IMAGE_TOOL}}" not in speech_skill and " speech --input " in speech_skill and "muse-tts" in speech_skill and "--input-file" in speech_skill
                report["speech"]=SPEECH["native_speech"](tool,env,work/"speech",ctx,a.audio);save()
                report["billing"]=BILLING["native_billing"](tool,env,work/"billing",ctx,MP4);save()
                report["extensions"]=EXTENSIONS["extensions_native"](tool,env,work/"extended",ctx,a.audio,MP4);save()
                for mode in ["normal","retry","expired","exhausted"]:
                    wd=work/mode;paths=inputs(wd,large=mode=="normal");fixture=MediaFixture(paths,mode);store=fixture.start_storage(ctx)
                    proxy=F["Proxy"](("127.0.0.1",0),F["Connect"]);proxy.handler=fixture.handler();proxy.context=ctx;F["serve"](proxy)
                    try:
                        env["HTTPS_PROXY"]=f"http://127.0.0.1:{proxy.server_address[1]}"
                        tag="native-local-test-"+mode
                        command=args_for(tool,wd,paths,tag)
                        result=invoke(command,env)
                        if mode=="exhausted":
                            failed=json.loads(result.stdout)
                            assert failed["status"]=="upload_failed" and failed["upload"]["generation_submitted"] is False
                            assert fixture.attempts==[1,2] and fixture.counts["generate"]==0
                            fixture.mode="normal"
                            result=invoke(command,env)
                        val=verify(result,fixture,home,tag,paths)
                        if mode=="normal":assert fixture.counts=={"create":1,"complete":1,"put":2,"generate":1,"download":1}
                        if mode=="retry":assert fixture.attempts==[1,2]
                        if mode=="expired":assert fixture.renewed=={IDS[0]} and fixture.attempts==[1,1]
                        if mode=="exhausted":assert fixture.attempts==[1,3] and fixture.counts["create"]==2
                        before=dict(fixture.counts)
                        assert invoke(command,env).returncode!=0 and fixture.counts==before
                        recovered=invoke([tool,"video","resume","--task-tag",tag],env)
                        assert recovered.returncode==0 and json.loads(recovered.stdout)["output_file"]==val["output_file"] and fixture.counts==before
                        report["scenarios"][mode]={"counts":fixture.counts,"put_attempts":fixture.attempts,"local_file_bytes":fixture.sizes,"no_duplicate_generation":True,"same_task_recovery":True}
                        save()
                    finally:
                        proxy.shutdown();proxy.server_close();store.shutdown();store.server_close()
        report["status"]="pass"
    except BaseException as e:
        report["status"]="fail";report["error"]=str(e)[-1500:];raise
    finally:save()
if __name__=="__main__":main()
