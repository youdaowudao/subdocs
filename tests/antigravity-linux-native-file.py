"""Actual Linux product Shell, native App/CLI and standard desktop entry; synthetic gateway only."""
import contextlib
import http.server
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import threading
import time

app, cli, evidence, source = map(Path, sys.argv[1:5])
cli_only = "--cli-only" in sys.argv[5:]
local_desktop = "--local-desktop" in sys.argv[5:]
assert os.environ.get("GITHUB_ACTIONS") == "true" or cli_only or local_desktop
assert os.getuid() != 0
assert not any(k.startswith("AGY_LLM_GATEWAY_") for k in os.environ)
assert not Path("/etc/antigravity/admin_settings.json").exists()
evidence.mkdir(parents=True, exist_ok=True)
key = "sk-synthetic-linux-native-file"
rotated = "sk-synthetic-linux-native-rotated"
nonce = secrets.token_hex(4)
records = []
lock = threading.Lock()

class Gateway(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def handle_request(self):
        auth = next((label for label,value in (("initial",key),("rotated",rotated)) if self.headers.get("Authorization") == "Bearer " + value),None)
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        prompt = next((p for p in ("app1", "app2", "cli", "app-rotated", "cli-rotated") if ("test-"+p+"-"+nonce).encode() in body), None)
        try:
            data=json.loads(body) if body else {}
        except ValueError:
            data={}
        actual_turn=isinstance(data,dict) and "contents" in data and "tools" in data
        with lock:
            records.append({"method": self.command, "path": self.path, "fixture": auth, "prompt": prompt, "nativeTurn":actual_turn})
        if not auth:
            self.send_error(401)
            return
        if self.path == "/v1beta/models":
            payload = {"models": [{"name": "models/gemini-3.8-flash"}]}
        elif self.path.startswith("/v1beta:"):
            payload = {}
        elif ":streamGenerateContent" in self.path and prompt:
            # The desktop also makes auxiliary title requests without tools.
            # Only a real Gemini-native turn with tools receives the nonce reply.
            reply=f"UseGoodAI reply {prompt} {nonce}" if actual_turn else "Synthetic title"
            payload = {"candidates": [{"index":0,"content":{"role":"model","parts":[{"text":reply}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":12,"candidatesTokenCount":8,"totalTokenCount":20}}
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
            self.wfile.write(("data: " + json.dumps(payload) + "\n\n").encode())
            return
        else:
            self.send_error(400)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(payload).encode())
    do_GET = do_POST = handle_request

def run(args, **kwargs):
    kwargs.setdefault("timeout", 30)
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **kwargs).stdout

def wait_window(env):
    for _ in range(75):
        p = subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "^Antigravity$"], env=env, text=True, capture_output=True)
        if p.returncode == 0 and p.stdout.strip():
            return p.stdout.splitlines()[-1]
        time.sleep(1)
    raise RuntimeError("visible App unavailable")

server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Gateway)
threading.Thread(target=server.serve_forever, daemon=True).start()
try:
    with tempfile.TemporaryDirectory(prefix="agy-native-file-", dir=os.environ.get("AGY_TEST_TEMP")) as folder:
        home = Path(folder)
        env = os.environ.copy()
        env.update(HOME=str(home), XDG_CONFIG_HOME=str(home/".config"), XDG_DATA_HOME=str(home/".local/share"), XDG_CACHE_HOME=str(home/".cache"))
        assert not any(n.startswith("AGY_LLM_GATEWAY_") for n in env)
        os.umask(0o077)
        config = home/".gemini/config/config.json"
        profile = home/".config/UseGoodAI/Antigravity"
        meta = profile/"native.json"
        baseline={"userSettings":{"enableAdc":False},"plugins":{},"useGoodAISyntheticProbe":"keep"}
        config.parent.mkdir(parents=True,mode=0o700)
        config.write_text(json.dumps(baseline))
        config.chmod(0o600)
        bin_dir=home/".local/bin";bin_dir.mkdir(parents=True)
        (bin_dir/"agy").symlink_to(cli.resolve())
        # Local CLI-only test must not read the actual host user manager.
        if cli_only or local_desktop:
            stub=bin_dir/"systemctl";stub.write_text("#!/bin/sh\nexit 1\n");stub.chmod(0o700)
        env.update(PATH=str(bin_dir)+":"+env["PATH"],SHELL="/bin/bash",ZDOTDIR=str(home))
        for k in ("GEMINI_HOME","USEGOODAI_KEY"):env.pop(k,None)
        url=f"http://127.0.0.1:{server.server_port}"
        script=source.read_text()
        fixed='BASE_URL="https://api.usegoodai.com"'
        assert script.count(fixed)==1
        script=script.replace(fixed,'BASE_URL="'+url+'"')
        app_home=home/"Downloads"/app.parent.name
        app_home.parent.mkdir()
        app_home.symlink_to(app.parent.resolve())
        assert app_home.name in ("Antigravity-x64","Antigravity-arm64")
        def invoke(action,k=None,want=True,extra=None):
            args=["/bin/bash","-s","--",action]
            callenv=dict(env,**(extra or {}))
            if k is not None:callenv["USEGOODAI_KEY"]=k
            p=subprocess.run(args,input=script,text=True,capture_output=True,env=callenv,timeout=40)
            out=p.stdout+p.stderr
            assert (p.returncode==0)==want,(action,p.returncode,out.replace(key,"[fixture]").replace(rotated,"[fixture]"))
            assert key not in out and rotated not in out
            (evidence/"shell.txt").open("a").write(f"{action}: code={p.returncode}\n{out}")
            return out
        assert "HTTP 401" in invoke("connect","sk-synthetic-rejected",False)
        assert json.loads(config.read_text())==baseline and not meta.exists()
        assert "AGY_LLM_GATEWAY_URL" in invoke("connect",key,False,{"AGY_LLM_GATEWAY_URL":"http://127.0.0.1:1"})
        # Migrate exact old product records and Bash source hook; leave user
        # values alone. All fixture keys are synthetic and never logged.
        profile.mkdir(parents=True)
        old=profile/"connection.json"
        old.write_text(json.dumps({"key":key,"models":["gemini-3.8-flash"],"appPath":str(app)}))
        legacy=profile/"cli.env"
        legacy.write_text("# UseGoodAI Antigravity CLI\nexport AGY_LLM_GATEWAY_URL="+url+"\nexport AGY_LLM_GATEWAY_API_KEY="+key+"\nexport AGY_LLM_GATEWAY_WIRE_PROTOCOL=genai\nexport AGY_LLM_GATEWAY_MODELS=gemini-3.8-flash\n")
        hook=run(["bash","-c",'printf "[ ! -r %q ] || . %q %s" "$1" "$1" "# UseGoodAI Antigravity CLI"',"bash",str(legacy)])
        rc=home/".bashrc";rc.write_text("# user fixture\n"+hook+"\n")
        invoke("connect",key)
        invoke("status")
        assert not old.exists() and not legacy.exists()
        assert rc.read_text()=="# user fixture\n"
        assert config.stat().st_mode&0o777==0o600 and meta.stat().st_mode&0o777==0o600
        assert key not in meta.read_text() and rotated not in meta.read_text()
        actual=json.loads(config.read_text())
        assert actual["gateway"]=={"enabled":True,"url":url,"apiKey":key,"wireProtocol":"genai"}
        assert all(actual[k]==v for k,v in baseline.items())
        def cli_chat(name,label):
            # Ordinary interactive Bash, no gateway variables injected.
            cmd=f"agy --print-timeout 30s -p test-{name}-{nonce}"
            output=run(["bash","--noprofile","--rcfile",str(rc),"-i","-c",cmd],env=env,cwd=home,timeout=65)
            (evidence/f"{name}.txt").write_text(output.replace(key,"[fixture]").replace(rotated,"[fixture]"))
            assert f"UseGoodAI reply {name} {nonce}" in output
            assert any(r["fixture"]==label and r["prompt"]==name and r["nativeTurn"] for r in records)
        def verify_current(k):
            assert config.stat().st_mode&0o777==0o600
            current=json.loads(config.read_text())
            assert current["gateway"]=={"enabled":True,"url":url,"apiKey":k,"wireProtocol":"genai"}
            assert current["useGoodAISyntheticProbe"]=="keep"
        def wait_clients():
            for _ in range(25):
                alive=False
                for name in ("Antigravity","antigravity","agy"):
                    p=subprocess.run(["pgrep","-u",str(os.getuid()),"-x",name],capture_output=True,text=True)
                    for pid in p.stdout.split():
                        state=subprocess.run(["ps","-p",pid,"-o","stat="],capture_output=True,text=True).stdout.strip()
                        if not state or state.startswith("Z"):continue
                        try:
                            proc=Path("/proc")/pid
                            # Only the test fixture's own updater is inert
                            # for this configuration transaction.
                            if (proc/"exe").resolve()==cli.resolve() and (proc/"cmdline").read_bytes().split(b"\0")[1:2]==[b"--bg-updater"]:continue
                        except OSError:pass
                        alive=True
                if not alive:return
                time.sleep(1)
            raise RuntimeError("official client did not normally exit")
        if cli_only:
            cli_chat("cli","initial")
            wait_clients()
            invoke("cli",rotated)
            cli_chat("cli-rotated","rotated")
            wait_clients()
            verify_current(rotated)
            invoke("restore")
            restored=json.loads(config.read_text())
            assert "gateway" not in restored and not meta.exists()
            assert restored["useGoodAISyntheticProbe"]=="keep"
        else:
            desktop = home/"antigravity.desktop"
            desktop.write_text(f'[Desktop Entry]\nType=Application\nName=Antigravity\nExec="{app}"\nTerminal=false\n')
            wm_log=(evidence/"window-manager.txt").open("w")
            wm = subprocess.Popen(["openbox"],env=env,stdout=wm_log,stderr=subprocess.STDOUT)
            try:
                time.sleep(2)
                assert wm.poll() is None,"window manager did not start"
                for name in ("app1","app2","app-rotated"):
                    if name=="app-rotated":
                        cli_chat("cli","initial")
                        wait_clients()
                        invoke("cli",rotated)
                        cli_chat("cli-rotated","rotated")
                        wait_clients()
                        invoke("open")
                        expected="rotated"
                    else:
                        subprocess.run(["gio","launch",str(desktop)],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
                        expected="initial"
                    wid=wait_window(env)
                    run(["xdotool","windowactivate","--sync",wid],env=env)
                    time.sleep(15)
                    assert run(["xdotool","getactivewindow"],env=env).strip()==wid
                    run(["import","-window","root",str(evidence/f"{name}-before.png")],env=env)
                    dims=dict(x.split("=",1) for x in run(["xdotool","getwindowgeometry","--shell",wid],env=env).splitlines() if "=" in x)
                    run(["xdotool","mousemove","--window",wid,str(int(dims["WIDTH"])*55//100),str(int(dims["HEIGHT"])-90),"click","1"],env=env)
                    assert run(["xdotool","getactivewindow"],env=env).strip()==wid
                    run(["xdotool","type","--clearmodifiers",f"test-{name}-{nonce}"],env=env)
                    run(["xdotool","key","--clearmodifiers","Return"],env=env)
                    for _ in range(50):
                        with lock:
                            hit=any(r["fixture"]==expected and r["prompt"]==name and r["nativeTurn"] for r in records)
                        if hit:break
                        time.sleep(1)
                    time.sleep(5)
                    assert run(["xdotool","getactivewindow"],env=env).strip()==wid
                    run(["import","-window","root",str(evidence/f"{name}-reply.png")],env=env)
                    run(["xdotool","key","--clearmodifiers","alt+F4"],env=env)
                    assert hit, "normal desktop entry native prompt not received"
                    time.sleep(6)
                    wait_clients()
                    verify_current(rotated if expected=="rotated" else key)
                invoke("restore")
                assert not meta.exists()
                current=json.loads(config.read_text())
                assert "gateway" not in current and current["useGoodAISyntheticProbe"]=="keep"
                assert "defaultModelId" not in current.get("models",{}) and "list" not in current.get("models",{})
                with lock:before=len(records)
                subprocess.run(["gio","launch",str(desktop)],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
                wid=wait_window(env)
                time.sleep(20)
                run(["import","-window","root",str(evidence/"restored.png")],env=env)
                run(["xdotool","key","--clearmodifiers","alt+F4"],env=env)
                with lock:assert len(records)==before, "restored App contacted mock"
                wait_clients()
            except Exception:
                with contextlib.suppress(Exception):
                    run(["import","-window","root",str(evidence/"failure-screen.png")],env=env)
                raise
            finally:
                if wm.poll() is None:wm.terminate()
                with contextlib.suppress(subprocess.TimeoutExpired):
                    wm.wait(timeout=5)
                wm_log.close()
finally:
    for pid in subprocess.run(["pgrep","-u",str(os.getuid()),"-x","antigravity"],capture_output=True,text=True).stdout.split():
        proc=Path("/proc")/pid
        try:
            exe=(proc/"exe").resolve()
            if exe==app.resolve() or (exe==cli.resolve() and (proc/"cmdline").read_bytes().split(b"\0")[1:2]==[b"--bg-updater"]):
                os.kill(int(pid),15)
        except (OSError,ValueError):pass
    server.shutdown()
    (evidence/"requests.json").write_text(json.dumps(records,indent=2))
