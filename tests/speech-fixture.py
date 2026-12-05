#!/usr/bin/env python3
"""Synthetic speech response and actual installed native invocation assertions.
No real customer data or Key; the only network endpoint is the local test proxy.
"""
import hashlib
import base64
import http.server
import json
import os
import pathlib
import runpy
import socket
import socketserver
import subprocess
import time

F = runpy.run_path(str(pathlib.Path(__file__).with_name("async-fixture.py")))
INLINE = "欢迎来到合成旁白验收。"
FILE_TEXT = ' 原文：“第一句” "exact"。\r\n第二句 don\'t — 原样。 '
FAIL = "合成测试：主站暂时失败"
DROP = "合成测试：发送后断开"
TRUNCATED = "合成测试：音频截断"
BAD_TYPE = "合成测试：错误类型"
MODES = {INLINE: "inline", FILE_TEXT: "file", FAIL: "http_error", DROP: "disconnect", TRUNCATED: "truncated", BAD_TYPE: "bad_type"}


class SpeechFixture:
    def __init__(self, audio, overrides=None):
        self.overrides = overrides or {}
        self.audio = pathlib.Path(audio).read_bytes()
        self.posts = []

    def handle(self, h):
        body = json.loads(h.rfile.read(int(h.headers["Content-Length"])))
        text = body.get("input")
        mode = MODES.get(text, "UNEXPECTED")
        voice, fmt, mime_override, audio_override = self.overrides.get(mode, ("alloy", "mp3", "audio/mpeg", self.audio))
        self.posts.append({"method": h.command, "path": h.path, "mode": mode,
                           "key_matches": h.headers.get("Authorization") == "Bearer " + F["FAKE_KEY"],
                           "exact_text_and_fields": body == {"model": "muse-tts", "input": text, "voice": voice, "response_format": fmt}
                           and text in MODES})
        assert h.command == "POST" and h.path == "/v1/audio/speech" and all(self.posts[-1][key] for key in ("key_matches", "exact_text_and_fields"))
        assert h.headers.get("Content-Type") == "application/json"
        if mode == "disconnect":
            h.close_connection = True
            return
        status, mime, data = 200, mime_override, audio_override
        if mode == "http_error":
            status, mime, data = 503, "application/json", b'{"error":"synthetic fixture body must not be logged"}'
        elif mode == "bad_type":
            mime = "application/json"
            data = b'{"error":"synthetic fixture body must not be logged"}'
        elif mode == "truncated":
            data = data[:-1]
        h.send_response(status)
        h.send_header("Content-Type", mime)
        h.send_header("Content-Length", str(len(self.audio) if mode == "truncated" else len(data)))
        h.send_header("X-Request-ID", "fixture-speech-" + mode)
        h.end_headers()
        h.wfile.write(data)
        h.close_connection = True

    def handler(self):
        state = self
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args): pass
            def do_POST(self): state.handle(self)
            def do_GET(self):
                state.posts.append({"method": self.command, "path": self.path, "mode": "UNEXPECTED"})
                self.send_error(400)
        return Handler

    def assert_modes(self, modes):
        assert [x["mode"] for x in self.posts] == modes, self.posts
        assert all(x["method"] == "POST" and x["path"] == "/v1/audio/speech" and x["key_matches"] and x["exact_text_and_fields"] for x in self.posts)


def invoke(args, env):
    return subprocess.run([str(x) for x in args], capture_output=True, text=True, encoding="utf-8", errors="replace", env=env, timeout=120)


def verify_audio(path, fixture):
    path = pathlib.Path(path)
    assert path.is_absolute() and path.suffix == ".mp3" and path.read_bytes() == fixture.audio, path
    return {"path": str(path), "bytes": path.stat().st_size, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def verify_failed(result, sent):
    assert result.returncode != 0 and not result.stdout.strip(), result.stdout
    value = json.loads(result.stderr)
    assert value["ok"] is False and value["request_sent"] is sent and value["error"] and "output_file" not in value, value
    assert "synthetic fixture body must not be logged" not in result.stderr and F["FAKE_KEY"] not in result.stderr
    return value


def native_speech(tool, env, work, ctx, audio):
    work.mkdir()
    output = work / "中文 音频"
    text_file = work / "原文 带空格.txt"
    text_file.write_bytes(b"\xef\xbb\xbf" + FILE_TEXT.encode())
    fixture = SpeechFixture(audio)
    proxy = F["Proxy"](("127.0.0.1", 0), F["Connect"])
    proxy.handler, proxy.context = fixture.handler(), ctx
    F["serve"](proxy)
    env = dict(env, HTTPS_PROXY=f"http://127.0.0.1:{proxy.server_address[1]}")
    results = {}
    try:
        def call(*args, name="展览 旁白.mp3"):
            return invoke([tool, "speech", *args, "--output-dir", output, "--output-name", name], env)
        for name, args in (("inline", ["--input", INLINE]), ("file", ["--input-file", text_file])):
            result = call(*args)
            assert result.returncode == 0, result.stderr
            value = json.loads(result.stdout)
            assert set(value) == {"ok","output_file"} and value["ok"]
            results[name] = verify_audio(value["output_file"], fixture)
            assert pathlib.Path(value["output_file"]).parent == output
        assert pathlib.Path(results["inline"]["path"]).name == "展览 旁白.mp3"
        assert pathlib.Path(results["file"]["path"]).name == "展览 旁白-2.mp3"
        before = {p.name for p in output.iterdir()}
        for text in (FAIL, DROP, TRUNCATED, BAD_TYPE):
            mode = MODES[text]
            results[mode] = verify_failed(call("--input", text, name=mode), True)
            assert {p.name for p in output.iterdir()} == before
        results["empty_input"] = verify_failed(call("--input", ""), False)
        results["conflicting_input"] = verify_failed(call("--input", INLINE, "--input-file", text_file), False)
        conflict = output / "not-a-directory"
        conflict.write_text("existing", encoding="utf-8")
        results["invalid_directory"] = verify_failed(invoke([tool,"speech","--input",INLINE,"--output-dir",conflict],env),False)
        assert conflict.read_text(encoding="utf-8") == "existing"
        # A real native TLS proxy rejection is a known pre-POST failure.
        connects = []
        class Refuse(socketserver.StreamRequestHandler):
            def handle(self):
                first = self.rfile.readline(4096)
                while self.rfile.readline(4096) not in (b"", b"\r\n"):
                    pass
                assert first == f'CONNECT {F["HOST"]}:443 HTTP/1.1\r\n'.encode()
                connects.append(1)
                self.wfile.write(b"HTTP/1.1 407 Proxy Authentication Required\r\nContent-Length: 0\r\n\r\n")
        refused = F["Proxy"](("127.0.0.1",0), Refuse)
        F["serve"](refused)
        try:
            refused_env = dict(env, HTTPS_PROXY=f"http://127.0.0.1:{refused.server_address[1]}")
            results["proxy_connect_refused"] = verify_failed(invoke([tool,"speech","--input",INLINE,"--output-dir",output],refused_env),False)
            assert connects == [1]
        finally:
            refused.shutdown(); refused.server_close()
        fixture.assert_modes(["inline","file","http_error","disconnect","truncated","bad_type"])
        assert verify_audio(results["inline"]["path"],fixture)["sha256"] == results["inline"]["sha256"]
        assert text_file.read_bytes() == b"\xef\xbb\xbf" + FILE_TEXT.encode()
        return {"outputs_and_errors":results, "posts":fixture.posts,
                "record_count":len(fixture.posts),"preserved_existing":True,"original_file_preserved":True,"refused_proxy_connects":len(connects),"refused_proxy_posts":0}
    finally:
        proxy.shutdown()
        proxy.server_close()


def playback(path):
    """Open an actual MP3 in the OS audio engine; no microphone or real service."""
    path = pathlib.Path(path).resolve()
    if os.name == "nt":
        # Exercise installed Windows audio engines, checking both open
        # and actual playback position. No PowerShell scriptblock is run
        # re-entrantly as a WPF dispatcher callback.
        mci = r'''
$ErrorActionPreference = 'Stop'
$source = @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
public class SpeechMciProbe {
    [DllImport("winmm.dll", CharSet=CharSet.Unicode)]
    private static extern int mciSendString(string cmd, StringBuilder result, int length, IntPtr callback);
    [DllImport("winmm.dll", CharSet=CharSet.Unicode)]
    private static extern bool mciGetErrorString(int code, StringBuilder result, int length);
    private static string Send(string command) {
        StringBuilder output = new StringBuilder(512);
        int code = mciSendString(command, output, output.Capacity, IntPtr.Zero);
        if (code != 0) {
            StringBuilder error = new StringBuilder(512);
            mciGetErrorString(code, error, error.Capacity);
            throw new InvalidOperationException("MCI error " + code + ": " + error.ToString());
        }
        return output.ToString();
    }
    public class Report {
        public bool opened { get; set; }
        public bool playing { get; set; }
        public int duration_ms { get; set; }
        public int position_ms { get; set; }
    }
    public static Report Run(string path) {
        Report result = new Report();
        string alias = "usegoodaispeechprobe";
        Send("open \"" + path + "\" type mpegvideo alias " + alias);
        try {
            result.opened = true;
            Send("set " + alias + " time format milliseconds");
            result.duration_ms = Int32.Parse(Send("status " + alias + " length"));
            if (result.duration_ms < 100) throw new InvalidOperationException("Invalid duration");
            Send("play " + alias);
            Stopwatch stop = Stopwatch.StartNew();
            while (stop.ElapsedMilliseconds < 5000 && result.position_ms < 100) {
                Thread.Sleep(40);
                result.position_ms = Int32.Parse(Send("status " + alias + " position"));
            }
            result.playing = result.position_ms >= 100;
            return result;
        } finally { try { Send("close " + alias); } catch {} }
    }
}
'@
Add-Type -TypeDefinition $source
[SpeechMciProbe]::Run($env:USEGOODAI_TEST_MP3) | ConvertTo-Json -Compress
'''
        wpf = r'''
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
        public double position_ms { get; set; }
    }
    private static void Pump() {
        DispatcherFrame frame = new DispatcherFrame();
        Dispatcher.CurrentDispatcher.BeginInvoke(DispatcherPriority.Background,
             (Action)delegate { frame.Continue = false; });
        Dispatcher.PushFrame(frame);
    }
    public static Report Run(string path) {
        Report result = new Report();
        MediaPlayer player = new MediaPlayer();
        string failure = null;
        player.MediaOpened += delegate { result.opened = true; };
        player.MediaFailed += delegate(object sender, System.Windows.ExceptionEventArgs e) { failure = e.ErrorException.Message; };
        try {
            player.Open(new Uri(path, UriKind.Absolute));
            Stopwatch stop = Stopwatch.StartNew();
            while (!result.opened && failure == null && stop.ElapsedMilliseconds < 10000) {
                Pump(); Thread.Sleep(40);
            }
            if (!result.opened || failure != null || !player.NaturalDuration.HasTimeSpan)
                throw new InvalidOperationException("WPF media open failed: " + failure);
            result.duration_ms = player.NaturalDuration.TimeSpan.TotalMilliseconds;
            if (result.duration_ms < 100) throw new InvalidOperationException("Invalid duration");
            player.Volume = 0.2;
            player.Play();
            stop.Restart();
            while (stop.ElapsedMilliseconds < 5000 && failure == null && result.position_ms < 100) {
                Pump(); Thread.Sleep(40);
                result.position_ms = player.Position.TotalMilliseconds;
            }
            result.playing = result.position_ms >= 100 && failure == null;
            return result;
        } finally { player.Close(); }
    }
}
'@
Add-Type -TypeDefinition $source -ReferencedAssemblies @('System.dll','WindowsBase.dll','PresentationCore.dll')
[SpeechWpfProbe]::Run($env:USEGOODAI_TEST_MP3) | ConvertTo-Json -Compress
'''
        env = dict(os.environ, USEGOODAI_TEST_MP3=str(path))
        attempts = []
        for engine, script in (("Windows MCI multimedia engine", mci), ("Windows WPF MediaPlayer (C# dispatcher)", wpf)):
            try:
                encoded = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
                result = subprocess.run(["powershell","-NoProfile","-STA","-EncodedCommand",encoded],capture_output=True,text=True,encoding="utf-8",errors="replace",env=env,timeout=35)
                if result.returncode:
                    attempts.append({"engine":engine,"opened":False,"playing":False,"error":result.stderr[-1000:]})
                    continue
                value = {"engine":engine, **json.loads(result.stdout.strip())}
                attempts.append(value)
                if value.get("opened") and value.get("playing"):
                    return {**value,"attempts":attempts}
            except (subprocess.TimeoutExpired, ValueError) as error:
                attempts.append({"engine":engine,"opened":False,"playing":False,"error":type(error).__name__})
        return {"engine":"Windows system media engines","opened":False,"playing":False,"attempts":attempts}
    if os.uname().sysname == "Darwin":
        info = subprocess.run(["/usr/bin/afinfo",str(path)],capture_output=True,text=True,timeout=10)
        play = subprocess.run(["/usr/bin/afplay",str(path)],capture_output=True,text=True,timeout=15)
        return {"engine":"macOS afplay","opened":info.returncode==0,"playing":play.returncode==0,
                "info":info.stdout[-1500:],"error":(info.stderr+play.stderr)[-600:]}
    raise RuntimeError("Desktop playback is only required on actual Mac/Windows")
