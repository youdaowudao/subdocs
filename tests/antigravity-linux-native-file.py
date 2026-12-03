"""Isolated synthetic gateway native file experiment, using a standard desktop entry."""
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

app, cli, evidence = map(Path, sys.argv[1:])
assert os.environ.get("GITHUB_ACTIONS") == "true"
assert os.getuid() != 0
assert not any(k.startswith("AGY_LLM_GATEWAY_") for k in os.environ)
assert not Path("/etc/antigravity/admin_settings.json").exists()
evidence.mkdir(parents=True, exist_ok=True)
key = "sk-synthetic-linux-native-file"
nonce = secrets.token_hex(4)
records = []
lock = threading.Lock()

class Gateway(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def handle_request(self):
        auth = self.headers.get("Authorization") == "Bearer " + key
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        prompt = next((p for p in ("app1", "app2", "cli") if ("test-"+p+"-"+nonce).encode() in body), None)
        with lock:
            records.append({"method": self.command, "path": self.path, "fixture": auth, "prompt": prompt})
        if not auth:
            self.send_error(401)
            return
        if self.path == "/v1beta/models":
            payload = {"models": [{"name": "models/gemini-3.8-flash"}]}
        elif self.path.startswith("/v1beta:"):
            payload = {}
        elif ":streamGenerateContent" in self.path and prompt:
            data = json.loads(body)
            assert "contents" in data and "tools" in data
            payload = {"candidates": [{"index":0,"content":{"role":"model","parts":[{"text":f"UseGoodAI reply {prompt} {nonce}"}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":12,"candidatesTokenCount":8,"totalTokenCount":20}}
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
    with tempfile.TemporaryDirectory(prefix="agy-native-file-") as folder:
        home = Path(folder)
        env = os.environ.copy()
        env.update(HOME=str(home), XDG_CONFIG_HOME=str(home/".config"), XDG_DATA_HOME=str(home/".local/share"), XDG_CACHE_HOME=str(home/".cache"))
        assert not any(n.startswith("AGY_LLM_GATEWAY_") for n in env)
        config = home/".gemini/config/config.json"
        config.parent.mkdir(parents=True, mode=0o700)
        baseline = {"userSettings":{"enableAdc":False},"plugins":{},"useGoodAISyntheticProbe":"keep"}
        data = dict(baseline, gateway={"enabled":True,"url":f"http://127.0.0.1:{server.server_port}","apiKey":key,"wireProtocol":"genai"}, models={"defaultModelId":"gemini-3.8-flash","list":[{"modelId":"gemini-3.8-flash"}]})
        with config.open("x") as f:
            os.fchmod(f.fileno(),0o600)
            json.dump(data,f)
        desktop = home/"antigravity.desktop"
        desktop.write_text(f'[Desktop Entry]\nType=Application\nName=Antigravity\nExec="{app}"\nTerminal=false\n')
        wm = subprocess.Popen(["openbox"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for name in ("app1","app2"):
                subprocess.run(["gio","launch",str(desktop)],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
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
                        hit=any(r["fixture"] and r["prompt"]==name for r in records)
                    if hit:break
                    time.sleep(1)
                time.sleep(5)
                assert run(["xdotool","getactivewindow"],env=env).strip()==wid
                run(["import","-window","root",str(evidence/f"{name}-reply.png")],env=env)
                run(["xdotool","key","--clearmodifiers","alt+F4"],env=env)
                assert hit, "normal desktop entry native prompt not received"
                time.sleep(6)
                assert config.stat().st_mode&0o777==0o600
                assert json.loads(config.read_text())["gateway"]==data["gateway"]
            output=run([str(cli),"--print-timeout","30s","-p",f"test-cli-{nonce}"],env=env,timeout=60)
            (evidence/"cli.txt").write_text(output.replace(key,"[fixture]"))
            assert f"UseGoodAI reply cli {nonce}" in output
            assert any(r["fixture"] and r["prompt"]=="cli" for r in records)
            config.write_text(json.dumps(baseline))
            with lock:before=len(records)
            subprocess.run(["gio","launch",str(desktop)],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
            wid=wait_window(env)
            time.sleep(20)
            run(["import","-window","root",str(evidence/"restored.png")],env=env)
            run(["xdotool","key","--clearmodifiers","alt+F4"],env=env)
            with lock:assert len(records)==before, "restored App contacted mock"
        finally:
            wm.terminate()
            with contextlib.suppress(subprocess.TimeoutExpired):
                wm.wait(timeout=5)
finally:
    server.shutdown()
    (evidence/"requests.json").write_text(json.dumps(records,indent=2))
