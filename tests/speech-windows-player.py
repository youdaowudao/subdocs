#!/usr/bin/env python3
"""Windows 10/11 x64 desktop playback only; actual local MP3, no settings changes.
First try WPF's system media engine with real assembly paths. If the runner
cannot initialize it, use the installed Edge's real local-file audio player.
"""
import base64
import hashlib
import json
import os
import pathlib
import shutil
import socket
import subprocess
import tempfile
import time
import urllib.request
from contextlib import closing
from websocket import create_connection

WPF = r'''
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName PresentationCore
$source = @'
using System;
using System.Diagnostics;
using System.Threading;
using System.Windows.Media;
using System.Windows.Threading;
public class SpeechWpfProbe {
    public class Report {
        public bool opened { get; set; }
        public bool playing { get; set; }
        public double duration_ms { get; set; }
        public double before_ms { get; set; }
        public double position_ms { get; set; }
        public string media_error { get; set; }
    }
    private static void Pump() {
        DispatcherFrame frame = new DispatcherFrame();
        Dispatcher.CurrentDispatcher.BeginInvoke(DispatcherPriority.Background, (Action)delegate { frame.Continue = false; });
        Dispatcher.PushFrame(frame);
    }
    public static Report Run(string path) {
        Report result = new Report();
        MediaPlayer player = new MediaPlayer();
        player.MediaOpened += delegate { result.opened = true; };
        player.MediaFailed += (s,e) => { result.media_error = e.ErrorException.Message; };
        try {
            player.Open(new Uri(path, UriKind.Absolute));
            Stopwatch stop = Stopwatch.StartNew();
            while (!result.opened && result.media_error == null && stop.ElapsedMilliseconds < 10000) {
                Pump(); Thread.Sleep(40);
            }
            if (!result.opened || result.media_error != null || !player.NaturalDuration.HasTimeSpan)
                return result;
            result.duration_ms = player.NaturalDuration.TimeSpan.TotalMilliseconds;
            player.Volume = 0.2;
            result.before_ms = player.Position.TotalMilliseconds;
            player.Play();
            stop.Restart();
            while (stop.ElapsedMilliseconds < 5000 && result.media_error == null && result.position_ms - result.before_ms < 100) {
                Pump(); Thread.Sleep(40);
                result.position_ms = player.Position.TotalMilliseconds;
            }
            result.playing = result.position_ms - result.before_ms >= 100 && result.media_error == null;
            return result;
        } finally { player.Close(); }
    }
}
'@
$refs = @([System.Diagnostics.Stopwatch].Assembly.Location, [System.Windows.Threading.Dispatcher].Assembly.Location, [System.Windows.Media.MediaPlayer].Assembly.Location)
if ($refs | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) }) { throw 'WPF reference assembly path not found' }
Add-Type -TypeDefinition $source -ReferencedAssemblies $refs
[SpeechWpfProbe]::Run($env:USEGOODAI_TEST_MP3) | ConvertTo-Json -Compress
'''
DIAGNOSTICS = r'''
$ErrorActionPreference = 'Stop'
$source = @'
using System.Runtime.InteropServices;
public class SpeechAudioDevices {
    [DllImport("winmm.dll")] public static extern uint waveOutGetNumDevs();
}
'@
Add-Type -TypeDefinition $source
$services = @(Get-Service Audiosrv,AudioEndpointBuilder -ErrorAction SilentlyContinue | ForEach-Object {
    @{name=$_.Name;status=$_.Status.ToString()}
})
@{audio_services=$services;waveout_devices=[SpeechAudioDevices]::waveOutGetNumDevs()} | ConvertTo-Json -Depth 3 -Compress
'''


def powershell_json(script, path, timeout=35):
    try:
        env = dict(os.environ, USEGOODAI_TEST_MP3=str(path))
        encoded = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
        r = subprocess.run(["powershell", "-NoProfile", "-STA", "-EncodedCommand", encoded],
                           env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
        if r.returncode:
            return {"opened": False, "playing": False, "error": r.stderr[-1600:]}
        return json.loads(r.stdout.strip())
    except (subprocess.TimeoutExpired, ValueError) as error:
        return {"opened": False, "playing": False, "error": type(error).__name__}


def edge_player(path, evidence):
    candidates = [pathlib.Path(os.environ[k]) / "Microsoft/Edge/Application/msedge.exe"
                  for k in ("ProgramFiles(x86)", "ProgramFiles", "ProgramW6432") if os.environ.get(k)]
    if shutil.which("msedge.exe"):
        candidates.append(pathlib.Path(shutil.which("msedge.exe")))
    binary = next((p for p in candidates if p.is_file()), None)
    if binary is None:
        raise RuntimeError("Installed Microsoft Edge not found")
    with socket.socket() as port_socket:
        port_socket.bind(("127.0.0.1", 0))
        port = port_socket.getsockname()[1]
    profile = tempfile.TemporaryDirectory(prefix="edge-audio-", dir=evidence.parent, ignore_cleanup_errors=True)
    proc = None
    ws = None
    serial = 0
    try:
        proc = subprocess.Popen([str(binary), f"--user-data-dir={profile.name}",
            f"--remote-debugging-port={port}", "--remote-debugging-address=127.0.0.1",
            "--no-first-run", "--no-default-browser-check", "--disable-background-networking",
            "--new-window", path.as_uri()], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        deadline = time.monotonic() + 30
        targets = []
        while time.monotonic() < deadline:
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=2) as response:
                    targets = [t for t in json.load(response) if t.get("type") == "page" and t.get("webSocketDebuggerUrl")]
                if targets:
                    break
            except (OSError, ValueError):
                pass
            time.sleep(.2)
        if not targets:
            raise RuntimeError("Edge local player did not start")
        target = next((t for t in targets if t.get("url", "").startswith("file:")), targets[0])
        ws = create_connection(target["webSocketDebuggerUrl"], timeout=8, suppress_origin=True)
        def cdp(method, params=None):
            nonlocal serial
            serial += 1
            ws.send(json.dumps({"id":serial, "method":method, "params":params or {}}))
            while True:
                msg = json.loads(ws.recv())
                if msg.get("id") == serial:
                    if "error" in msg:
                        raise RuntimeError(str(msg["error"]))
                    return msg["result"]
        def evaluate(expression, *, gesture=False, promise=False):
            r = cdp("Runtime.evaluate", {"expression":expression, "returnByValue":True,
                                          "userGesture":gesture, "awaitPromise":promise})
            if "exceptionDetails" in r:
                raise RuntimeError(str(r["exceptionDetails"])[:600])
            return r["result"].get("value")
        def state():
            return evaluate('''(() => {
              const m=document.querySelector('audio,video');
              if(!m)return {found:false};
              return {found:true,url:location.href,duration:Number.isFinite(m.duration)?m.duration:null,
                readyState:m.readyState,currentTime:m.currentTime,paused:m.paused,ended:m.ended,
                decoded_audio_bytes: typeof m.webkitAudioDecodedByteCount==='number' ? m.webkitAudioDecodedByteCount : null,
                media_error:m.error?{code:m.error.code,message:m.error.message}:null};
            })()''')
        def capture(name):
            image = cdp("Page.captureScreenshot", {"format":"png"})
            (evidence/name).write_bytes(base64.b64decode(image["data"]))
        cdp("Page.navigate", {"url":path.as_uri()})
        deadline = time.monotonic()+20
        while time.monotonic()<deadline:
            meta = state()
            if meta.get("found") and meta.get("duration") and meta.get("readyState",0)>=2:
                break
            time.sleep(.1)
        else:
            raise RuntimeError("Edge did not decode actual MP3 metadata")
        assert 0.5 <= meta["duration"] <= 2.0 and not meta["media_error"], meta
        evaluate("(()=>{const m=document.querySelector('audio,video');m.pause();m.currentTime=0;return true})()")
        before = state()
        capture("edge-player-before.png")
        # Real browser media element, actual playback with a user gesture;
        # do not simulate time or replace the audio file.
        evaluate("(async()=>{const m=document.querySelector('audio,video');await m.play();return true})()",gesture=True,promise=True)
        samples=[]
        deadline=time.monotonic()+5
        after=None
        while time.monotonic()<deadline:
            sample=state()
            samples.append(sample)
            if sample.get("media_error"):
                break
            if (not sample.get("paused",True) and not sample.get("ended",True)
                    and sample.get("readyState",0)>=2 and sample.get("currentTime",0)-before["currentTime"]>=.1):
                after=sample
                break
            time.sleep(.04)
        capture("edge-player-after.png")
        record={"before":before,"after":after,"samples":samples,"source":path.as_uri(),
                "sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"bytes":path.stat().st_size}
        (evidence/"edge-playback-states.json").write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding="utf-8")
        assert after and after["media_error"] is None and 0.5<=after["duration"]<=2.0, record
        # If this browser exposes a decoded audio counter, verify it as well.
        if after["decoded_audio_bytes"] is not None:
            assert after["decoded_audio_bytes"]>0, after
        return {"engine":"Microsoft Edge actual local MP3 player","opened":True,"playing":True,
                "duration_ms":after["duration"]*1000,"before_ms":before["currentTime"]*1000,
                "position_ms":after["currentTime"]*1000,"media_error":None,
                "decoded_audio_bytes":after["decoded_audio_bytes"],"before":before,"after":after}
    finally:
        if ws:
            try:
                ws.send(json.dumps({"id":serial+1,"method":"Browser.close"}))
            except OSError:
                pass
            ws.close()
        if proc:
            try: proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                proc.terminate()
                try: proc.wait(timeout=5)
                except subprocess.TimeoutExpired: proc.kill()
        profile.cleanup()


def playback(path, evidence):
    path = pathlib.Path(path).resolve()
    evidence = pathlib.Path(evidence)
    diagnostics = powershell_json(DIAGNOSTICS,path,timeout=20)
    wpf = {"engine":"Windows WPF MediaPlayer (C# dispatcher, exact references)",**powershell_json(WPF,path)}
    if (wpf.get("opened") and wpf.get("playing") and not wpf.get("media_error")
            and 500<=wpf.get("duration_ms",0)<=2000 and wpf.get("position_ms",0)-wpf.get("before_ms",0)>=100):
        return {**wpf,"attempts":[wpf],"diagnostics":diagnostics}
    try:
        edge = edge_player(path,evidence)
        return {**edge,"attempts":[wpf,edge],"diagnostics":diagnostics}
    except Exception as error:
        return {"engine":"Windows desktop media playback","opened":False,"playing":False,
                "attempts":[wpf,{"engine":"Microsoft Edge","error":str(error)[-1500:]}],"diagnostics":diagnostics}
