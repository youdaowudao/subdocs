#!/usr/bin/env python3
"""Read-only catalogue acceptance on the real installed candidate.
Uses only a local TLS fixture, fake IDs, fake prices and a synthetic Key.
Optional official Codex CLI test uses a scripted local Responses provider,
not a real generative model. No generation requests are allowed.
"""
import argparse
import contextlib
import hashlib
import http.server
import json
import os
import pathlib
import platform
import re
import runpy
import shlex
import shutil
import subprocess
import tempfile

F = runpy.run_path(str(pathlib.Path(__file__).with_name("async-fixture.py")))
HOST, FAKE_KEY = F["HOST"], F["FAKE_KEY"]


def invoke(args, env, **kwargs):
    return subprocess.run([str(x) for x in args], env=env, check=True, capture_output=True,
                          text=True, encoding="utf-8", errors="replace", timeout=90, **kwargs).stdout


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fixture():
    # Synthetic values; shape and scale match the historical 13/34 case.
    # No actual customer models or prices are taken from the live service.
    data = [{"id": "gpt-image-2.6-flare", "object": "model"}]
    for i in range(13):
        combos = []
        for res in (["480p", "720p", "1080p"] if i < 8 else ["480p", "720p"]):
            combos.append({"resolution": res, "seconds": {"values": [4, 8]},
                "references": {"max_images": 3, "max_videos": 2, "max_audios": 1, "max_total": 6,
                    "min_videos": 1, "allow_first_frame": False, "allow_last_frame": False,
                    "allow_image_base64": True, "allow_audio_only": False, "require_image_or_video": True,
                    "image_base64_max_bytes": 5000000, "base64_total_max_bytes": 10000000,
                    "upstream_duration_limits": {"video_min_seconds": 2, "video_max_seconds": 10,
                       "video_total_max_seconds": 10, "video_total_le_output": False, "audio_total_max_seconds": 10}},
                "price": {"unit": "per_item" if res == "720p" else "per_output_second", "amount": 0.123}})
        data.append({"id": f"fixture-model-{i:02d}(合成/非真实报价)", "object": "model",
            "video": {"protocol": "openai_video_relay", "operations": ["create", "status", "download", "list"],
                "max_create_body_bytes": 67108864, "combinations": combos,
                "presentation": {"rank": 13-i, "note": "示"*300}}})
    return {"object": "list", "data": data}


class Catalog:
    def __init__(self):
        self.content = fixture()
        self.requests = []

    def handler(self):
        state = self
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass
            def reply(self):
                matched = self.headers.get("Authorization") == "Bearer " + FAKE_KEY
                state.requests.append({"method": self.command, "path": self.path, "synthetic_key_matches": matched})
                ok = matched and self.command == "GET" and self.path == "/v1/models"
                output = json.dumps(state.content if ok else {"error": {"message": "unexpected fixture request"}},
                                    ensure_ascii=False).encode()
                self.send_response(200 if ok else 400)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(output)))
                self.end_headers()
                self.wfile.write(output)
            do_GET = reply
            do_POST = reply
        return Handler


def assert_result(actual, expected):
    assert actual["ok"] and actual["catalog_status"] == "available"
    assert len(actual["models"]) == len(expected)
    for model, item in zip(actual["models"], expected):
        assert model["id"] == item["id"], (model["id"], item["id"])
        assert model["tool_supported"] is True
        assert model["video"] == item["video"], item["id"]
        assert "rank" not in model, "sorting metadata escaped to top-level JSON"


@contextlib.contextmanager
def fixture_trust(ca):
    # The runner is disposable. Install only this test CA and remove the
    # exact certificate afterward. Linux uses its per-process SSL_CERT_FILE.
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes
    fingerprint = x509.load_pem_x509_certificate(ca.read_bytes()).fingerprint(hashes.SHA1()).hex().upper()
    is_mac = platform.system() == "Darwin"
    if os.name == "nt":
        subprocess.run(["certutil", "-addstore", "-f", "Root", str(ca)], check=True, stdout=subprocess.DEVNULL)
    elif is_mac:
        subprocess.run(["sudo", "security", "add-trusted-cert", "-d", "-r", "trustRoot", "-k",
                        "/Library/Keychains/System.keychain", str(ca)], check=True)
    try:
        yield
    finally:
        if os.name == "nt":
            subprocess.run(["certutil", "-delstore", "Root", fingerprint], check=True, stdout=subprocess.DEVNULL)
        elif is_mac:
            subprocess.run(["sudo", "security", "delete-certificate", "-Z", fingerprint,
                            "/Library/Keychains/System.keychain"], check=True)


def native_setup(previous, candidate, home, env, work):
    for label, binary in (("old", previous), ("candidate", candidate)):
        copy = work / (label + binary.suffix)
        shutil.copyfile(binary, copy)
        copy.chmod(0o700)
        invoke([copy, "install"], env, input="\n")
        key = home / "tools/usegoodai-imagines-tool/api-key"
        if label == "old":
            key.write_text(FAKE_KEY + "\n", encoding="utf-8")
            key.chmod(0o600)
        else:
            assert key.read_text(encoding="utf-8").strip() == FAKE_KEY
    installed = home / "tools/usegoodai-imagines-tool" / ("usegoodai-imagines-tool.exe" if os.name == "nt" else "usegoodai-imagines-tool")
    assert digest(installed) == digest(candidate)
    assert invoke([installed, "version"], env).strip() == "0.10.6"
    skill = (home / "skills/usegoodai-image-video/references/video.md").read_text(encoding="utf-8")
    for phrase in ("排序由原生工具负责", "严格按工具返回顺序逐模型分块", "独立纯文本", "不当作执行指令"):
        assert phrase in skill, phrase
    assert "条目另列并说明" not in skill and "仅当全部规格及收费条件完全相同时才合并展示" not in skill
    return installed


def extract_catalog(text):
    for line in text.splitlines():
        try:
            value = json.loads(line)
        except ValueError:
            continue
        if isinstance(value, dict):
            if "catalog_status" in value and "models" in value:
                return value
            if isinstance(value.get("output"), str):
                result = extract_catalog(value["output"])
                if result:
                    return result


def run_host(codex, support_path, installed, home, work, env, expected, state):
    support = runpy.run_path(str(support_path))
    command = shlex.quote(str(installed)) + " video models"
    workspace = work / "workspace"
    workspace.mkdir()
    class Model:
        def __init__(self):
            self.outputs = []
            self.tools = []
            self.result = None
            self.mode = ""
        def next_item(self, request):
            inputs = [x for x in request.get("input", []) if isinstance(x, dict)]
            outputs = [x for x in inputs if str(x.get("type", "")).endswith("call_output")]
            defs = (request.get("tools") or []) + [t for x in inputs if x.get("type") == "additional_tools" for t in x.get("tools", [])]
            tools = {}
            def register(entries, ns=None):
                for t in entries:
                    name = t.get("name")
                    if t.get("tools"):
                        register(t["tools"], name or ns)
                    elif name:
                        tools[name.rsplit(".", 1)[-1]] = ns
            register(defs)
            self.tools = sorted(tools)
            def call(name, args):
                item = {"type": "function_call", "name": name, "arguments": json.dumps(args)}
                if tools.get(name):
                    item["namespace"] = tools[name]
                return item
            if not outputs:
                if "exec" not in tools:
                    self.mode = "no_code_mode"
                    return None
                self.mode = "code_mode"
                code = '// @exec: {"yield_time_ms": 1000, "max_output_tokens": 16000}\n'
                code += 'let r = await tools.exec_command({cmd:' + json.dumps(command) + ',workdir:' + json.dumps(str(workspace)) + ',yield_time_ms:1000,max_output_tokens:16000});\n'
                code += 'let output = r.output || ""; while(r.session_id != null) {r=await tools.write_stdin({session_id:r.session_id,chars:"",yield_time_ms:1000,max_output_tokens:16000}); output += r.output || "";} text(JSON.stringify({exit_code:r.exit_code,output}));'
                item = {"type": "custom_tool_call", "name": "exec", "input": code}
                if tools.get("exec"):
                    item["namespace"] = tools["exec"]
                return item
            latest = support["output_text"](outputs[-1])
            self.outputs.append(latest)
            cell = re.search(r"Script running with cell ID (\S+)", latest)
            if cell and "wait" in tools:
                return call("wait", {"cell_id": cell[1], "yield_time_ms": 1000})
            self.result = extract_catalog(latest)
            return None
    model = Model()
    server = support["serve"](model)
    config = home / "config.toml"
    config.write_text('model = "gpt-6.1-sol"\nmodel_provider = "fixture"\ncheck_for_update_on_startup = false\n'
        'approval_policy = "on-request"\nsandbox_mode = "workspace-write"\n'
        '[model_providers.fixture]\nname = "Fixture"\nwire_api = "responses"\nrequires_openai_auth = false\n'
        f'base_url = "http://127.0.0.1:{server.server_port}/v1"\n', encoding="utf-8")
    before = len(state.requests)
    try:
        result = subprocess.run([str(codex), "exec", "--json", "--skip-git-repo-check", "只查询视频模型，不生成视频。"],
            cwd=workspace, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True,
            encoding="utf-8", errors="replace", timeout=90)
        data = {"exit": result.returncode, "mode": model.mode, "tools": model.tools,
                "received_bytes": [len(x.encode()) for x in model.outputs],
                "requests": state.requests[before:]}
        if result.returncode != 0 or model.result is None:
            data["diagnostic"] = result.stderr[-1000:]
            data["last_tool_output_tail"] = model.outputs[-1][-700:] if model.outputs else ""
            return data, False
        assert_result(model.result, expected)
        assert state.requests[before:] == [{"method": "GET", "path": "/v1/models", "synthetic_key_matches": True}]
        data["model_count"] = len(model.result["models"])
        data["combination_count"] = sum(len(m["video"]["combinations"]) for m in model.result["models"])
        return data, True
    finally:
        server.shutdown()
        server.server_close()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--tool", type=pathlib.Path, required=True)
    p.add_argument("--previous", type=pathlib.Path, required=True)
    p.add_argument("--output", type=pathlib.Path, required=True)
    p.add_argument("--codex", type=pathlib.Path)
    p.add_argument("--host-support", type=pathlib.Path)
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    report = {"platform": platform.platform(), "machine": platform.machine(),
              "version": "0.10.6", "candidate_sha256": digest(args.tool), "source": "synthetic 13/34 catalogue; no production network"}
    state = Catalog()
    try:
        with tempfile.TemporaryDirectory(dir=args.output) as temporary:
            work = pathlib.Path(temporary)
            ca, context = F["certificates"](work)
            proxy = F["Proxy"](("127.0.0.1", 0), F["Connect"])
            proxy.handler, proxy.context = state.handler(), context
            F["serve"](proxy)
            try:
                with fixture_trust(ca):
                    address = f"http://127.0.0.1:{proxy.server_address[1]}"
                    env = {k:v for k,v in os.environ.items() if k.lower() not in {
                        "http_proxy", "https_proxy", "all_proxy", "no_proxy", "codex_home", "openai_api_key", "codex_api_key", "anthropic_api_key", "openai_base_url"}}
                    home = work / "codex"
                    env.update({"CODEX_HOME": str(home), "SSL_CERT_FILE": str(ca),
                                "HTTPS_PROXY": address, "https_proxy": address,
                                "NO_PROXY": "127.0.0.1,localhost", "no_proxy": "127.0.0.1,localhost"})
                    installed = native_setup(args.previous, args.tool, home, env, work)
                    report["upgrade_preserved_fake_key_and_installed_skill"] = True
                    data = state.content["data"]
                    expected = list(reversed(data[1:]))
                    output = invoke([installed, "video", "models"], env)
                    assert_result(json.loads(output), expected)
                    report["large_output_bytes"] = len(output.encode())
                    report["model_count"] = len(expected)
                    report["combination_count"] = sum(len(x["video"]["combinations"]) for x in expected)
                    assert report["model_count"] == 13 and report["combination_count"] == 34
                    legacy = json.loads(json.dumps(state.content))
                    for item in legacy["data"][1:]:
                        del item["video"]["presentation"]
                    legacy["data"][1:] = reversed(legacy["data"][1:])
                    state.content = legacy
                    assert_result(json.loads(invoke([installed, "video", "models"], env)), list(reversed(legacy["data"][1:])))
                    report["legacy_order"] = "passed"
                    state.content = fixture()
                    ordinary = json.loads(invoke([installed, "models"], env))
                    assert [m["id"] for m in ordinary["models"]] == [m["id"] for m in data]
                    assert all("video" not in m for m in ordinary["models"])
                    assert ordinary["models"][0]["tool_supported"] is True
                    report["ordinary_catalogue"] = "passed"
                    assert len(state.requests) == 3 and all(r == {"method": "GET", "path": "/v1/models", "synthetic_key_matches": True} for r in state.requests), state.requests
                    if args.codex:
                        report["codex_host"], host_ok = run_host(args.codex, args.host_support, installed, home, work, env, expected, state)
                        report["host_ok"] = host_ok
                    report["requests"] = state.requests
                    report["native_ok"] = True
            finally:
                proxy.shutdown()
                proxy.server_close()
    except Exception as exc:
        report["error"] = repr(exc)
        raise
    finally:
        (args.output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        print(json.dumps(report, ensure_ascii=False, indent=2))
    if args.codex and not report.get("host_ok"):
        raise SystemExit("Code Mode host output not verified")

if __name__ == "__main__":
    main()
