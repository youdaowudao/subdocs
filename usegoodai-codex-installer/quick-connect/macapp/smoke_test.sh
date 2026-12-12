#!/bin/bash
# Disposable Apple Silicon runner only. This suite exercises the signed candidate
# from its .app. The browser-download/Gatekeeper check has its own result.
set -euo pipefail
export LC_ALL=en_US.UTF-8
test "$GITHUB_ACTIONS" = true && test "$(uname -m)" = arm64 || exit 2
app="$(cd "$1" && pwd -P)"
base="$(cd "$(dirname "$0")/../../.." && pwd -P)"
evidence="$RUNNER_TEMP/helper-screen"
monitor="$RUNNER_TEMP/assistant-window"
mkdir -p "$evidence"
cd "$base"
swiftc tests/auto-connect/mac-window.swift -o "$monitor"
codesign --verify --deep --strict "$app"
shasum -a 256 "$app/Contents/MacOS/launcher" > "$evidence/launcher.sha256"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$lsregister" -f "$app"
handler="$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var u=$.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.URLWithString("usegoodai://import")); u.isNil() ? "" : u.path.js')"
test "$(cd "$handler" && pwd -P)" = "$app"
test ! -e "$HOME/.codex"
mkdir -m 700 "$HOME/.codex"
test ! -e "$HOME/.codex/auth.json"
# Keep this run completely offline with respect to the API service.
cp /etc/hosts "$RUNNER_TEMP/assistant-hosts.saved"
cleanup() {
  sudo cp "$RUNNER_TEMP/assistant-hosts.saved" /etc/hosts
  "$lsregister" -u "$app" || true
}
trap cleanup EXIT
printf '\n127.0.0.1 api.usegoodai.com\n' | sudo tee -a /etc/hosts >/dev/null
sudo dscacheutil -flushcache
python3 -c 'import socket;assert socket.gethostbyname("api.usegoodai.com")=="127.0.0.1"'
check() {
  local name="$1" pattern="$2"
  shift 2
  for _ in $(seq 1 22); do
    if "$monitor" "$app" "$evidence/$name.png" "$pattern" "$@" > "$evidence/$name.txt" 2>&1; then
      cat "$evidence/$name.txt"
      return
    fi
    sleep 1
  done
  cat "$evidence/$name.txt"
  return 1
}
# Duplicate calls must reach the same window. Bad and unsupported links never
# write even when .codex already exists.
open 'usegoodai://import?v=2&app=codex&name=test'
check cold '不完整'
"$monitor" "$app" "$evidence/obstructed.png" '-' obstruct
open "usegoodai://import?v=2&app=image&key=synthetic_image_token&base_url=https%3A%2F%2Fexample.invalid"
check unexpected-address '不完整'
open 'usegoodai://import?v=3&app=codex&key=synthetic_codex_token'
check unsupported '不支持'
open 'usegoodai://import?v=2&app=claude&key=synthetic_claude_token'
check claude 'Windows'
test ! -e "$HOME/.codex/auth.json" && test ! -e "$HOME/.codex/config.toml" || exit 1
open "usegoodai://import?v=2&app=codex&key=synthetic_codex_token&name=Actions"
check codex '导入成功'
python3 - <<'PY'
import json
from pathlib import Path
home = Path.home()/'.codex'
assert json.loads((home/'auth.json').read_text())['OPENAI_API_KEY']=='synthetic_codex_token'
assert 'base_url = "https://api.usegoodai.com"' in (home/'config.toml').read_text()
assert not (home/'tools/usegoodai-imagines-tool/api-key').exists()
PY
cp "$HOME/.codex/auth.json" "$RUNNER_TEMP/mock-auth"
open "usegoodai://import?v=2&app=image&key=synthetic_image_token&name=Actions"
test_key="$HOME/.codex/tools/usegoodai-imagines-tool/api-key"
for _ in $(seq 1 40); do test ! -s "$test_key" || break; sleep 1; done
test "$(cat "$test_key")" = synthetic_image_token
check image '导入成功'
cmp "$HOME/.codex/auth.json" "$RUNNER_TEMP/mock-auth"
if pgrep -x Terminal >/dev/null; then echo 'Unexpected Terminal';exit 1;fi
check finish '导入成功' click 180 -45
sleep 1
check reset '已接入'
if grep -q '导入成功' "$evidence/reset.txt"; then echo 'Finish click had no effect'; exit 1; fi
# A launch from Finder and an explicit URL must leave the window on screen.
open "$app"
sleep 3
check finder 'Codex.*Antigravity'
test "$(pgrep -x launcher | wc -l | tr -d ' ')" = 1
echo 'PASS one visible signed picker, offline readback for distinct Codex and image links; no Terminal'

# The old second Mac App upgraded files without requiring credentials.
# The directory being moved here was created by this disposable suite above.
stop_picker() {
  local pid
  pid="$(pgrep -x launcher)"
  [[ "$(ps -p "$pid" -o command=)" == "$app/Contents/MacOS/launcher"* ]] || return 1
  kill -TERM "$pid"
  for _ in $(seq 1 20); do
    if ! kill -0 "$pid" 2>/dev/null; then return; fi
    sleep 0.25
  done
  return 1
}
stop_picker
mv "$HOME/.codex" "$RUNNER_TEMP/new-install"
published=docs/public/install/usegoodai-imagines-tool
current="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$published/latest.json")"
old_tool="$(find "$published/releases" -type f -name '*-darwin-arm64' ! -path "*/v$current/*")"
test -f "$old_tool"
cp "$old_tool" "$RUNNER_TEMP/previous-image"
chmod 700 "$RUNNER_TEMP/previous-image"
for kind in saved missing; do
  mkdir -m 700 "$HOME/.codex"
  printf 'synthetic_old_image_key\n' | CODEX_HOME="$HOME/.codex" "$RUNNER_TEMP/previous-image" install --key-stdin >/dev/null
  tool="$HOME/.codex/tools/usegoodai-imagines-tool"
  cp "$tool/api-key" "$RUNNER_TEMP/previous-key"
  if [[ "$kind" = missing ]]; then mv "$tool/api-key" "$RUNNER_TEMP/removed-key"; fi
  printf 'kept\n' > "$tool/history.fixture"
  open "$app"
  check "before-update-$kind" '更新' click 338 177
  check "after-update-$kind" '已更新到'
  python3 - "$published" "$tool" "$kind" "$RUNNER_TEMP" <<'VERIFY'
from pathlib import Path
import sys,json,hashlib
release,tool,kind,temp=map(Path,sys.argv[1:])
info=json.loads((release/'latest.json').read_text())
expected=info['files']['darwin/arm64']['sha256']
assert json.loads((tool/'install-manifest.json').read_text())['version']==info['version']
assert hashlib.sha256((tool/'usegoodai-imagines-tool').read_bytes()).hexdigest()==expected
key=tool/'api-key'
if str(kind)=='saved':
    assert key.read_bytes()==(temp/'previous-key').read_bytes()
else:
    assert not key.exists()
assert (tool/'history.fixture').read_text()=='kept\n'
assert not (Path.home()/'.codex/auth.json').exists()
print('PASS signed Mac update from previous version, credential mode',kind,'history retained, program',expected)
VERIFY
  if [[ "$kind" = missing ]];then
    open 'usegoodai://import?v=2&app=image&key=synthetic_restored_key'
    check 'added-key-after-update' '导入成功'
    test "$(cat "$test_key")" = synthetic_restored_key
    test "$(cat "$tool/history.fixture")" = kept
    cmp "$tool/usegoodai-imagines-tool" "$published/releases/v$current/usegoodai-imagines-tool-v$current-darwin-arm64"
  fi
  stop_picker
  mv "$HOME/.codex" "$RUNNER_TEMP/after-update-$kind"
done
