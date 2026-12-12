#!/usr/bin/env python3
"""Exercise the customer's interactive Shell command using a fake local App and Key."""
import errno
import json
import struct
import os
import pathlib
import pty
import select
import signal
import subprocess
import tempfile
import termios
import time
import unittest


SCRIPT = pathlib.Path(__file__).resolve().parents[1] / "install" / "antigravity.sh"
PATH_PROMPT = "文件夹路径".encode()
KEY_PROMPT = "请输入 Gemini 分组 API Key：".encode()
KEY = b"sk-fake-visible-key"


def executable(path, content="#!/bin/sh\nexit 0\n"):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content)
    path.chmod(0o755)


def app(path, version="2.37.0"):
    executable(path / "antigravity")
    (path / "resources/bin").mkdir(parents=True)
    # Official Electron ASAR index shape with only its public package metadata.
    package=json.dumps({"name":"antigravity","productName":"Antigravity","version":version}).encode()
    index=json.dumps({"files":{"package.json":{"offset":"0","size":len(package)}}}).encode()
    padding=b"\0"*((-len(index))%4)
    header=struct.pack("<II",4+len(index)+len(padding),len(index))+index+padding
    (path / "resources/app.asar").write_bytes(struct.pack("<II",4,len(header))+header+package)
    (path / "resources/bin/language_server").touch()


@unittest.skipUnless(os.uname().sysname == "Linux", "Linux official archive layout")
class InputTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home = pathlib.Path(self.tmp.name) / "home"
        self.home.mkdir(mode=0o700)
        self.bin = pathlib.Path(self.tmp.name) / "bin"
        executable(self.bin / "curl", "#!/bin/sh\nprintf 401\n")
        executable(self.bin / "systemctl", "#!/bin/sh\nexit 1\n")
        executable(self.bin / "xdg-user-dir", '#!/bin/sh\nprintf "%s\\n" "$TEST_DOWNLOAD_DIR"\n')
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / ".config"),
                        PATH=f"{self.bin}:{os.environ['PATH']}", TEST_DOWNLOAD_DIR=str(self.home / "下载资料"))
        self.env.pop("USEGOODAI_KEY", None)
        self.env.pop("GEMINI_HOME",None)
        for name in list(self.env):
            if name.startswith("AGY_LLM_GATEWAY_"):self.env.pop(name)

    def interact(self, manual=None):
        pid, master = pty.fork()
        if pid == 0:
            os.execvpe("bash", ["bash", str(SCRIPT)], self.env)
        output = b""
        waited = False
        deadline = time.monotonic() + 10

        def receive():
            nonlocal output
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([master], [], [], remaining)[0]:
                self.fail(f"timed out; {output!r}")
            try:
                chunk = os.read(master, 4096)
            except OSError as error:
                if error.errno == errno.EIO:
                    return False
                raise
            output += chunk
            return bool(chunk)

        try:
            if manual is not None:
                while PATH_PROMPT not in output:
                    self.assertTrue(receive(), output)
                os.write(master, manual.encode() + b"\n")
            while KEY_PROMPT not in output:
                self.assertTrue(receive(), output)
            if manual is None:
                self.assertNotIn(PATH_PROMPT, output)
            self.assertFalse(termios.tcgetattr(master)[3] & termios.ECHO,
                             "echo must already be off when the Key prompt is visible")
            os.write(master, KEY + b"\n")
            while receive():
                pass
            _, status = os.waitpid(pid, 0)
            waited = True
            self.assertEqual(os.waitstatus_to_exitcode(status), 1)
            self.assertNotIn(KEY, output, "the Key must not be echoed in the terminal")
            self.assertIn(b"HTTP 401", output)
            self.assertFalse((self.home / ".gemini/config/config.json").exists())
        finally:
            os.close(master)
            if not waited:
                os.kill(pid, signal.SIGKILL)
                os.waitpid(pid, 0)

    def test_standard_download_extracted_app(self):
        app(self.home / "Downloads/Antigravity-x64")
        self.interact()

    def test_xdg_localized_arm64_download_directory(self):
        app(self.home / "下载资料/Antigravity-arm64")
        self.interact()

    def test_manual_folder_with_spaces_and_tilde_no_recursive_search(self):
        app(self.home / "other/My App")
        self.interact("~/other/My App/")

    def test_direct_executable_and_ide_not_selected(self):
        executable(self.bin / "antigravity")  # a same-named non-App CLI/IDE
        path = self.home / "other/Antigravity-x64"
        app(path)
        self.interact(str(path / "antigravity"))


@unittest.skipUnless(os.uname().sysname == "Linux", "Linux native configuration fixture")
class CLIConfigTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home=pathlib.Path(self.tmp.name)/"用户 Home"
        self.home.mkdir(mode=0o700)
        self.bin=pathlib.Path(self.tmp.name)/"bin"
        executable(self.bin/"curl", """#!/bin/sh
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then shift; printf '%s' '{"models":[{"name":"models/gemini-3.8-flash"},{"name":"models/gemini-image"}]}' > "$1"; fi
  shift
done
cat >/dev/null
printf 200
""")
        executable(self.bin/"systemctl","#!/bin/sh\nexit 1\n")
        executable(self.home/".local/bin/agy", """#!/bin/sh
if [ "$1" = --version ]; then echo 1.5.22; exit 0; fi
python3 -c 'import os,json,pathlib
assert not any(n.startswith("AGY_LLM_GATEWAY_") for n in os.environ)
g=json.loads((pathlib.Path.home()/".gemini/config/config.json").read_text())["gateway"]
assert g["url"]=="https://api.usegoodai.com" and g["wireProtocol"]=="genai" and g["apiKey"]=="sk-fake-visible-key"
print("native-cli-configured")'
""")
        self.env=dict(os.environ,HOME=str(self.home),SHELL="/bin/bash",XDG_CONFIG_HOME=str(self.home/".config"),
                      ZDOTDIR=str(self.home),PATH=f"{self.bin}:{self.home/'.local/bin'}:{os.environ['PATH']}",USEGOODAI_KEY=KEY.decode())
        self.env.pop("GEMINI_HOME",None)
        for name in list(self.env):
            if name.startswith("AGY_LLM_GATEWAY_"):self.env.pop(name)
        self.rc=self.home/".bashrc"
        self.rc.write_text("# user shell setup\nexport MY_SETTING=keep\n")
        self.rc.chmod(0o644)
        self.config=self.home/".config/UseGoodAI/Antigravity"
        self.native=self.home/".gemini/config/config.json"
        self.meta=self.config/"native.json"

    def invoke(self,action,expect=0,extra=None):
        env=dict(self.env,**(extra or {}))
        p=subprocess.run(["bash","-s","--",action],input=SCRIPT.read_text(),env=env,capture_output=True,text=True,timeout=15)
        self.assertEqual(p.returncode,expect,p.stdout+p.stderr)
        self.assertNotIn(KEY.decode(),p.stdout+p.stderr)
        return p.stdout+p.stderr

    def baseline(self,data):
        self.native.parent.mkdir(parents=True,mode=0o700,exist_ok=True)
        self.native.parent.parent.chmod(0o700)
        self.native.write_text(json.dumps(data),encoding="utf-8")
        self.native.chmod(0o600)

    def test_cli_only_repeat_rotate_and_restore(self):
        original={"userSettings":{"keep":True},"models":{"defaultModelId":"original.model","list":[{"modelId":"original.model"}],"other":"keep"}}
        self.baseline(original)
        before_rc=self.rc.read_bytes()
        for _ in range(2):
            self.assertIn("运行 agy",self.invoke("cli"))
        config=json.loads(self.native.read_text())
        self.assertEqual(config["gateway"]["apiKey"],KEY.decode())
        self.assertEqual(config["models"]["other"],"keep")
        self.assertEqual(config["userSettings"],original["userSettings"])
        self.assertEqual(self.native.stat().st_mode&0o777,0o600)
        self.assertEqual(self.meta.stat().st_mode&0o777,0o600)
        self.assertNotIn(KEY.decode(),self.meta.read_text())
        self.assertEqual(self.rc.read_bytes(),before_rc)
        self.assertFalse((self.config/"cli.env").exists())
        p=subprocess.run([str(self.home/".local/bin/agy")],env={k:v for k,v in self.env.items() if k!="USEGOODAI_KEY"},capture_output=True,text=True,timeout=10)
        self.assertEqual(p.returncode,0,p.stderr)
        self.assertIn("native-cli-configured",p.stdout)
        self.invoke("connect",extra={"USEGOODAI_KEY":"sk-fake-rotated"})
        self.assertEqual(json.loads(self.native.read_text())["gateway"]["apiKey"],"sk-fake-rotated")
        self.assertIn("已保存",self.invoke("status"))
        self.invoke("cli-restore")
        self.assertEqual(json.loads(self.native.read_text()),original)
        self.assertFalse(self.meta.exists())
        self.assertEqual(self.rc.read_bytes(),before_rc)

    def test_legacy_profile_and_shell_hook_migrate(self):
        self.config.mkdir(parents=True,mode=0o700)
        for p in (self.config.parent,self.config.parent.parent):p.chmod(0o700)
        old=self.config/"connection.json"
        old.write_text(json.dumps({"key":KEY.decode(),"models":["gemini-3.8-flash"],"appPath":""}))
        env_file=self.config/"cli.env"
        env_file.write_text("# UseGoodAI Antigravity CLI\nexport AGY_LLM_GATEWAY_URL=https://api.usegoodai.com\nexport AGY_LLM_GATEWAY_API_KEY="+KEY.decode()+"\nexport AGY_LLM_GATEWAY_WIRE_PROTOCOL=genai\nexport AGY_LLM_GATEWAY_MODELS=gemini-3.8-flash\n")
        old.chmod(0o600);env_file.chmod(0o600)
        hook=subprocess.check_output(["bash","-c",'printf "[ ! -r %q ] || . %q %s" "$1" "$1" "# UseGoodAI Antigravity CLI"',"bash",str(env_file)],text=True)
        base=self.rc.read_text()
        self.rc.write_text(base+hook+"\n")
        self.invoke("connect",extra={"AGY_LLM_GATEWAY_URL":"https://api.usegoodai.com","AGY_LLM_GATEWAY_API_KEY":KEY.decode(),"AGY_LLM_GATEWAY_WIRE_PROTOCOL":"genai","AGY_LLM_GATEWAY_MODELS":"gemini-3.8-flash"})
        self.assertFalse(old.exists())
        self.assertFalse(env_file.exists())
        self.assertEqual(self.rc.read_text(),base)
        self.assertTrue(self.native.exists())
        self.invoke("restore")
        self.assertFalse(self.native.exists())

    def test_fish_legacy_path_preserved_without_key(self):
        fish=self.home/".config/fish/conf.d/usegoodai-antigravity-cli.fish"
        fish.parent.mkdir(parents=True,mode=0o700)
        for d in (fish.parent.parent,fish.parent.parent.parent):d.chmod(0o700)
        fish.write_text("# UseGoodAI Antigravity CLI\nset -gx AGY_LLM_GATEWAY_URL https://api.usegoodai.com\nset -gx AGY_LLM_GATEWAY_API_KEY "+KEY.decode()+"\nset -gx AGY_LLM_GATEWAY_WIRE_PROTOCOL genai\nset -gx AGY_LLM_GATEWAY_MODELS gemini-3.8-flash\nfish_add_path --path \"$HOME/.local/bin\"\n")
        fish.chmod(0o600)
        self.invoke("cli")
        self.assertNotIn(KEY.decode(),fish.read_text())
        self.assertIn("fish_add_path",fish.read_text())
        self.invoke("restore")
        self.assertFalse(self.native.exists())
        self.assertIn("fish_add_path",fish.read_text())

    def test_old_app_and_unsafe_file_refused(self):
        app(self.home/"Downloads/Antigravity-x64","2.35.2")
        self.assertIn("2.37.0", self.invoke("connect",1))
        self.assertFalse(self.native.exists())
        # Keep the old app test separate from the unsafe native-file case.
        (self.home/"Downloads/Antigravity-x64/resources/app.asar").unlink()
        self.baseline({})
        self.native.chmod(0o664)
        before=self.native.read_bytes()
        self.assertIn("不安全",self.invoke("connect",1))
        self.assertEqual(self.native.read_bytes(),before)

    def test_compatibility_open_returns_without_injecting_gateway(self):
        root=self.home/"Downloads/Antigravity-x64"
        app(root)
        executable(root/"antigravity", """#!/bin/bash
if compgen -e | grep -q '^AGY_LLM_GATEWAY_';then exit 2;fi
printf '%s' "$$" > "$HOME/launched-pid"
exec sleep 8
""")
        self.invoke("connect")
        started=time.monotonic()
        self.invoke("open")
        self.assertLess(time.monotonic()-started,4)
        pid_file=self.home/"launched-pid"
        for _ in range(40):
            if pid_file.exists():break
            time.sleep(.05)
        self.assertTrue(pid_file.exists())
        pid=int(pid_file.read_text())
        # The PID is the process started by the isolated fake App, not a
        # real client. Stop only after checking its exact executable/argv.
        proc=pathlib.Path("/proc")/str(pid)
        if proc.exists() and proc.joinpath("cmdline").read_bytes().split(b"\0")[:2]==[b"sleep",b"8"]:
            os.kill(pid,signal.SIGTERM)

    def test_invalid_key_before_writing(self):
        executable(self.bin/"curl","#!/bin/sh\nprintf 401\n")
        self.assertIn("HTTP 401",self.invoke("cli",1))
        self.assertFalse(self.native.exists())
        self.assertFalse(self.meta.exists())

    def test_foreign_url_and_user_session_refused(self):
        self.assertIn("AGY_LLM_GATEWAY_URL",self.invoke("connect",1,{"AGY_LLM_GATEWAY_URL":"https://foreign.invalid"}))
        envd=self.home/".config/environment.d/50-foreign.conf"
        envd.parent.mkdir(parents=True,mode=0o700)
        envd.parent.parent.chmod(0o700)
        envd.write_text("AGY_LLM_GATEWAY_URL=https://foreign.invalid\n")
        self.assertIn("外来 Linux 会话",self.invoke("connect",1))
        self.assertFalse(self.native.exists())
        envd.unlink()
        executable(self.bin/"systemctl","#!/bin/sh\nprintf 'AGY_LLM_GATEWAY_URL=https://foreign.invalid\n'\n")
        self.assertIn("Linux 用户会话",self.invoke("connect",1))
        self.assertFalse(self.native.exists())

    def test_foreign_gateway_and_tampering_not_overwritten(self):
        self.baseline({"gateway":{"url":"https://foreign.invalid"}})
        old=self.native.read_bytes()
        self.invoke("connect",1)
        self.assertEqual(self.native.read_bytes(),old)
        self.native.unlink()
        self.invoke("connect")
        data=json.loads(self.native.read_text())
        data["gateway"]["url"]="https://foreign.invalid"
        self.native.write_text(json.dumps(data))
        modified=self.native.read_bytes()
        self.invoke("restore",1)
        self.assertEqual(self.native.read_bytes(),modified)
        self.assertTrue(self.meta.exists())

    def test_duplicate_json_and_symlink_refused(self):
        self.baseline({})
        self.native.write_text('{"gateway":{},"gateway":{}}')
        self.invoke("connect",1)
        self.native.unlink()
        external=self.home/"external.json"
        external.write_text("{}")
        self.native.symlink_to(external)
        self.invoke("connect",1)
        self.assertEqual(external.read_text(),"{}")

    def test_unsupported_old_client_and_active_lock(self):
        executable(self.home/".local/bin/agy","#!/bin/sh\necho 1.5.18\n")
        self.assertIn("1.5.22",self.invoke("cli",1))
        self.assertFalse(self.native.exists())
        executable(self.home/".local/bin/agy","#!/bin/sh\necho 1.5.22\n")
        lock=self.config/"native.lock"
        lock.mkdir(parents=True,mode=0o700)
        for p in (self.config,self.config.parent,self.config.parent.parent):p.chmod(0o700)
        (lock/"pid").write_text(str(os.getpid()))
        (lock/"pid").chmod(0o600)
        self.assertIn("另一个接入操作",self.invoke("cli",1))
        self.assertFalse(self.native.exists())

if __name__=="__main__":
    unittest.main(verbosity=2)
