#!/bin/bash
# Run against the frozen signed ZIP in a clean, disposable graphical session.
# No real API request is made, even for a negative case.
# The old script generates disposable inputs only. Every visible click,
# migration and restore here must run against the signed candidate.
set -euo pipefail
test "$GITHUB_ACTIONS" = true && test "$(uname -m)" = arm64 || exit 2
app="$(cd "$1" && pwd -P)"
runner="$app/Contents/MacOS/launcher"
evidence="$RUNNER_TEMP/exact-entry-evidence"
config="$HOME/.gemini/config/config.json"
meta="$HOME/Library/Application Support/UseGoodAI/Antigravity/native.json"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
test ! -e "$config" && test ! -e "$meta" || exit 1
cp /etc/hosts "$RUNNER_TEMP/gateway-hosts.saved"
cleanup() {
  sudo cp "$RUNNER_TEMP/gateway-hosts.saved" /etc/hosts
  "$lsregister" -u "$app" || true
}
trap cleanup EXIT
printf '\n127.0.0.1 api.usegoodai.com\n' | sudo tee -a /etc/hosts >/dev/null
sudo dscacheutil -flushcache
python3 -c 'import socket;assert socket.gethostbyname("api.usegoodai.com")=="127.0.0.1"'
swiftc tests/auto-connect/mac-window.swift -o "$RUNNER_TEMP/check-window"
verify() {
  python3 - "$1" "$config" "$meta" <<'PY'
import json,sys,stat
from pathlib import Path
key,cfg,meta=sys.argv[1],Path(sys.argv[2]),Path(sys.argv[3])
assert all(stat.S_IMODE(path.stat().st_mode)==0o600 for path in [cfg,meta])
data=json.loads(cfg.read_text())
assert data['gateway']=={'enabled':True,'wireProtocol':'genai','url':'https://api.usegoodai.com','apiKey':key}
assert not data.get('models',{}).get('list')
assert key not in meta.read_text()
PY
}
observe() {
  local stage="$1" pattern="$2"
  shift 2
  for _ in $(seq 1 18);do
    if "$RUNNER_TEMP/check-window" "$app" "$evidence/$stage.png" "$pattern" "$@" > "$evidence/$stage.txt" 2>&1;then return 0;fi
    sleep 1
  done
  cat "$evidence/$stage.txt"
  return 1
}
old="$RUNNER_TEMP/previous-configuration"
profile='Library/Application Support/UseGoodAI/Antigravity'
fish='.config/fish/conf.d/usegoodai-antigravity-cli.fish'
test ! -e "$HOME/.codex"
test ! -e "$HOME/$fish" && test ! -e "$HOME/$profile/connection.json" && test ! -e "$HOME/$profile/cli.env" || exit 1
mkdir -p "$HOME/$profile" "$(dirname "$HOME/$fish")"
for style in bash zsh fish app both;do
  wanted="$style"
  case "$style" in
    bash|zsh) cp "$old/$style/$profile/cli.env" "$HOME/$profile/cli.env" ;;
    fish) cp "$old/$style/$fish" "$HOME/$fish" ;;
    app) cp "$old/app/$profile/connection.json" "$HOME/$profile/connection.json" ;;
    both)
      cp "$old/bash/$profile/cli.env" "$HOME/$profile/cli.env"
      cp "$old/app/$profile/connection.json" "$HOME/$profile/connection.json"
      wanted=app ;;
  esac
  open "$app"
  observe "$style-before" '一键接入.*Antigravity.*国产模型.*接入' click 180 -45
  observe "$style-visible" '导入成功.*Antigravity.*网络异常'
  verify "sk-synthetic-legacy-$wanted"
  test ! -e "$HOME/$fish" && test ! -e "$HOME/$profile/connection.json" && test ! -e "$HOME/$profile/cli.env" || exit 1
  if pgrep -x Antigravity || pgrep -x Terminal || pgrep -x Safari; then echo 'Unexpected app opened';exit 1;fi
  observe "$style-close" '导入成功.*Antigravity.*网络异常' click 13 14
  for _ in $(seq 1 10);do pgrep -f "^$runner" >/dev/null || break; sleep 1;done
  if pgrep -f "^$runner";then echo 'Assistant did not close';exit 1;fi
  "$runner" --antigravity restore
  test ! -e "$config" && test ! -e "$meta" || exit 1
  echo "PASS offline migration from 1.0.4 $style and restore"
done
if printf 'short\n' | "$runner" --antigravity connect;then echo 'short input accepted'; exit 1;fi
test ! -e "$config" && test ! -e "$meta" || exit 1
printf 'synthetic_gateway_offline\n' | "$runner" --antigravity connect > "$evidence/command.txt"
grep -q '网络异常' "$evidence/command.txt"
verify synthetic_gateway_offline
"$runner" --antigravity restore
test ! -e "$config" && test ! -e "$meta" || exit 1
"$lsregister" -f "$app"
handler="$(osascript -l JavaScript -e 'ObjC.import("AppKit"); var u=$.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.URLWithString("usegoodai://import")); u.isNil() ? "" : u.path.js')"
test "$(cd "$handler" && pwd -P)" = "$app"
open 'usegoodai://import?v=2&app=antigravity&key=synthetic_gateway_link&name=Actions'
seen=0
for _ in $(seq 1 40); do
  if "$RUNNER_TEMP/check-window" "$app" "$evidence/signed-link.png" '导入成功.*Antigravity.*网络异常' > "$evidence/signed-link.txt" 2>&1;then seen=1;break;fi
  sleep 1
done
cat "$evidence/signed-link.txt"
test "$seen" = 1
verify synthetic_gateway_link
if pgrep -x Antigravity || pgrep -x Terminal;then echo 'client or terminal reopened';exit 1;fi
"$runner" --antigravity status | grep -F '已保存 UseGoodAI'
"$runner" --antigravity restore
test ! -e "$config" && test ! -e "$meta" || exit 1
echo 'PASS frozen signed gateway, command and visible system website link, offline readback and restore'
