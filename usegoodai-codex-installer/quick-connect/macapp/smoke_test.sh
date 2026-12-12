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
