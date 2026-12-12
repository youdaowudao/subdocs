#!/usr/bin/env bash
# UseGoodAI Antigravity App / CLI 接入命令，macOS / Linux；不安装二进制、不需要 sudo。
# Parse the complete downloaded script before executing any early-return action.
main() {
set -euo pipefail
VERSION="1.0.8"
BASE_URL="https://api.usegoodai.com"
system="$(uname -s)"
case "$system" in
  Linux) profile_dir="${XDG_CONFIG_HOME:-$HOME/.config}/UseGoodAI/Antigravity" ;;
  Darwin) profile_dir="$HOME/Library/Application Support/UseGoodAI/Antigravity" ;;
  *) printf '此命令只用于 Linux 和 Mac。\n' >&2; exit 1 ;;
esac
profile="$profile_dir/connection.json"
cli_env="$profile_dir/cli.env"
cli_fish="${XDG_CONFIG_HOME:-$HOME/.config}/fish/conf.d/usegoodai-antigravity-cli.fish"
cli_marker='# UseGoodAI Antigravity CLI'
cli_hook="$(printf '[ ! -r %q ] || . %q %s' "$cli_env" "$cli_env" "$cli_marker")"

find_cli() {
  local p
  p="$(command -v agy 2>/dev/null || true)"
  if [[ -n "$p" && -f "$p" && -x "$p" ]]; then printf '%s\n' "$p"; return; fi
  if [[ -f "$HOME/.local/bin/agy" && -x "$HOME/.local/bin/agy" ]]; then printf '%s\n' "$HOME/.local/bin/agy"; return; fi
  return 1
}

action=connect
if [[ ${1:-} != --* && -n ${1:-} ]]; then action="$1"; shift; fi
explicit=""
from_assistant=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-assistant) [[ "$system" = Darwin ]] || exit 2; from_assistant=1; shift ;;
    --app) [[ $# -ge 2 ]] || { echo '--app 后面需要软件路径'; exit 2; }; explicit="$2"; shift 2 ;;
    *) echo '用法：connect [--app 路径]、open [--app 路径]、restore、status、cli、cli-restore、version'; exit 2 ;;
  esac
done
case "$action" in
  version) echo "$VERSION"; exit ;;
  connect|open|status|cli|restore|cli-restore) ;;
  menu) [[ "$system" = Darwin ]] || exit 2;;
  *) echo '用法：connect、open、restore、status、cli、cli-restore、version'; exit 2 ;;
esac
if [[ "$system" = Linux ]] && ! command -v python3 >/dev/null 2>&1; then
  echo '本机需要已有 Python 3 来读取和合并 JSON 配置；未安装任何依赖。' >&2
  exit 1
fi

# JSON: Linux uses existing Python 3; Mac uses built-in JXA, no new tool installation.
json_tool() {
  local mode="$1"
  if [[ "$system" = Darwin ]]; then
    /usr/bin/osascript -l JavaScript -e '
ObjC.import("Foundation");
function run(argv) {
  var text=ObjC.unwrap($.NSString.alloc.initWithDataEncoding($.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile,$.NSUTF8StringEncoding));
  function ids(list) {
    var seen={}, out=[];
    list.forEach(function(v) {
      var id=String(v).trim().replace(/^models\//,"");
      if(!/^gemini-[a-z0-9][a-z0-9.-]*$/.test(id)||/image|embedding|audio|tts|live|robotics/.test(id)||seen[id])return;
      seen[id]=true;out.push(id);
    });
    var order=["gemini-3.8-flash","gemini-4-hydrogen","gemini-4-carbon","gemini-3.1-pro-preview"];
    for(var i=0;i<order.length;i++){var x=out.indexOf(order[i]);if(x>=0){out.splice(x,1);out.unshift(order[i]);break;}}
    if(!out.length)throw Error("没有可用 Gemini 编程模型");
    return out;
  }
  if(argv[0]==="save") {
    var a=text.split("\n");return JSON.stringify({key:a[0],models:a[1].split(","),appPath:a[2]},null,2);
  }
  var p=JSON.parse(text);
  if(argv[0]==="notice"){
    var code=(p.error||{}).code||p.code;
    var hints={INSUFFICIENT_BALANCE:"余额不足。",API_KEY_DISABLED:"密钥已停用。",
      API_KEY_EXPIRED:"密钥已过期。",INVALID_API_KEY:"密钥无效。",ACCESS_DENIED:"当前 IP 受限。",
      API_KEY_QUOTA_EXHAUSTED:"密钥额度已用完。",QUOTA_EXHAUSTED:"密钥额度已用完。"};
    return Object.prototype.hasOwnProperty.call(hints,code)?code+"\n"+hints[code]:"";
  }
  if(argv[0]==="models"){
    if(p.nextPageToken||!Array.isArray(p.models))throw Error("模型列表不完整");
    return ids(p.models.filter(function(x){return !x.supportedGenerationMethods||!x.supportedGenerationMethods.length||x.supportedGenerationMethods.indexOf("generateContent")>=0||x.supportedGenerationMethods.indexOf("streamGenerateContent")>=0;}).map(function(x){return x.name;})).join(",");
  }
  if(!/^[A-Za-z0-9_-]{16,128}$/.test(p.key)||!Array.isArray(p.models))throw Error("配置无效");
  return p.key+"\n"+ids(p.models).join(",")+"\n"+(p.appPath||"");
}' "$mode"
  else
    if ! command -v python3 >/dev/null 2>&1; then
      echo '本机需要已有 Python 3 来读取 Gemini 原生 JSON 模型列表；未安装任何依赖。' >&2
      return 1
    fi
    python3 -c '
import json, re, sys
def ids(values):
    out = []
    for value in values:
        model = str(value).strip()
        if model.startswith("models/"): model = model[7:]
        if (re.fullmatch(r"gemini-[a-z0-9][a-z0-9.-]*", model)
                and not re.search(r"image|embedding|audio|tts|live|robotics", model)
                and model not in out):
            out.append(model)
    if not out:
        raise ValueError("没有可用 Gemini 编程模型")
    for preferred in ["gemini-3.8-flash", "gemini-4-hydrogen", "gemini-4-carbon", "gemini-3.1-pro-preview"]:
        if preferred in out:
            out.remove(preferred); out.insert(0, preferred); break
    return out
try:
    mode = sys.argv[1]
    if mode == "save":
        key, models, app = sys.stdin.read().splitlines()[:3]
        print(json.dumps({"key": key, "models": models.split(","), "appPath": app}, ensure_ascii=False, indent=2))
    else:
        data = json.load(sys.stdin)
        if mode == "models":
            if data.get("nextPageToken") or not isinstance(data.get("models"), list):
                raise ValueError("模型列表不完整")
            print(",".join(ids(x.get("name", "") for x in data["models"]
                if not x.get("supportedGenerationMethods") or
                {"generateContent", "streamGenerateContent"}.intersection(x["supportedGenerationMethods"]))))
        else:
            key = data["key"]
            if not re.fullmatch(r"sk-[A-Za-z0-9_-]+", key):
                raise ValueError("配置无效")
            print(key); print(",".join(ids(data["models"]))); print(data.get("appPath", ""))
except (ValueError, TypeError, KeyError):
    sys.exit(1)
' "$mode"
  fi
}

resolve_app() {
  local p="$1"
  [[ -n "$p" && "$p" != *$'\n'* ]] || return 1
  case "$p" in '~/'*) p="$HOME/${p:2}" ;; esac
  p="${p%/}"
  if [[ "$system" = Darwin && "$p" = *.app ]]; then
    if [[ -x "$p/Contents/MacOS/Antigravity" ]]; then p="$p/Contents/MacOS/Antigravity"
    else p="$p/Contents/MacOS/antigravity"; fi
  elif [[ "$system" = Linux ]]; then
    # The official Linux App is an archive; accept its extracted folder or executable.
    if [[ -d "$p" ]]; then p="$p/antigravity"; fi
    p="$(readlink -f -- "$p" 2>/dev/null)" || return 1
    # Do not confuse the standalone IDE / CLI with the official Electron App.
    [[ -f "${p%/*}/resources/app.asar" && -f "${p%/*}/resources/bin/language_server" ]] || return 1
  fi
  case "${p##*/}" in antigravity|Antigravity) ;; *) return 1 ;; esac
  [[ -f "$p" && -x "$p" ]] || return 1
  local parent
  parent="$(cd "$(dirname "$p")" && pwd -P)" || return 1
  if [[ "$system" = Darwin && ! -f "$parent/../Resources/app.asar" ]]; then return 1; fi
  printf '%s/%s\n' "$parent" "${p##*/}"
}

find_app() {
  local p found root variant download_dir=""
  if [[ -n "$explicit" ]]; then resolve_app "$explicit"; return; fi
  if [[ -n "${app_path:-}" ]]; then resolve_app "$app_path" && return; fi
  if [[ "$system" = Darwin ]]; then
    for p in "$HOME/Applications/Antigravity.app" '/Applications/Antigravity.app'; do
      found="$(resolve_app "$p")" && { printf '%s\n' "$found"; return; }
    done
  else
    if command -v xdg-user-dir >/dev/null 2>&1; then
      download_dir="$(xdg-user-dir DOWNLOAD 2>/dev/null || true)"
    fi
    # Direct checks only: never recursively search the user's files.
    for root in "$HOME" "$download_dir" "$HOME/Downloads" "$HOME/下载" "$HOME/Applications" /opt; do
      [[ -n "$root" ]] || continue
      for variant in Antigravity-x64 Antigravity-arm64; do
        found="$(resolve_app "$root/$variant")" && { printf '%s\n' "$found"; return; }
      done
    done
  fi
  p="$(command -v antigravity 2>/dev/null || true)"
  [[ -z "$p" ]] || { found="$(resolve_app "$p")" && { printf '%s\n' "$found"; return; }; }
  return 1
}

# Mac and Linux App 2.37+/CLI 1.5.22+ share native per-user configuration.
# Reuse the same transaction in the downloaded command and signed Mac App.
# No key is passed in argv, exported to the graphical session, or kept in metadata.
mac_fail() { printf '%s\n' "$1" >&2; return 1; }
native_stat() {
  if [[ "$system" = Darwin ]];then
    case "$1" in owner) /usr/bin/stat -f '%u' "$2";; mode) /usr/bin/stat -f '%Lp' "$2";; esac
  else
    case "$1" in owner) /usr/bin/stat -c '%u' -- "$2";; mode) /usr/bin/stat -c '%a' -- "$2";; esac
  fi
}
mac_owned_path() {
  local p="$1" kind="$2" owner mode
  [[ ! -L "$p" ]] || return 1
  if [[ "$kind" = dir ]]; then [[ -d "$p" ]] || return 1; else [[ -f "$p" ]] || return 1; fi
  owner="$(native_stat owner "$p")" || return 1
  mode="$(native_stat mode "$p")" || return 1
  [[ "$owner" = "$(id -u)" && "$mode" =~ ^[0-7]{3,4}$ ]] || return 1
  (( (8#$mode & 022) == 0 )) || return 1
  # Do not silently inherit an unknown ACL which might grant other accounts access.
  if [[ "$system" = Darwin ]]; then
    /bin/ls -lde "$p" | /usr/bin/awk 'NR>1 && $0 !~ /everyone deny delete$/ {bad=1} END {exit bad?1:0}'
  else
    # GNU ls uses + for extended ACLs. Refuse unknown grants rather than
    # accepting a mode which alone does not describe the effective access.
    LC_ALL=C /bin/ls -ld -- "$p" | /usr/bin/awk 'NR==1 {exit substr($1,11,1)=="+"?1:0}'
  fi
}
mac_safe_existing() {
  [[ ! -e "$1" && ! -L "$1" ]] || mac_owned_path "$1" "$2"
}
mac_ver_at_least() {
  local v="$1" needed="$2" a b c x y z
  [[ "$v" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || return 1
  a=${BASH_REMATCH[1]}; b=${BASH_REMATCH[2]}; c=${BASH_REMATCH[3]}
  [[ "$needed" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || return 1
  x=${BASH_REMATCH[1]}; y=${BASH_REMATCH[2]}; z=${BASH_REMATCH[3]}
  (( 10#$a > 10#$x || (10#$a==10#$x && (10#$b>10#$y || (10#$b==10#$y && 10#$c>=10#$z))) ))
}
# The official archive's top-level version is Electron, not Antigravity.
# Read only package.json from its bounded ASAR index; do not execute the App.
linux_app_version() {
  python3 -c '
import json, re, struct, sys
from pathlib import Path
try:
    p=Path(sys.argv[1]).parent/"resources/app.asar"
    with p.open("rb") as f:
        marker,header_size=struct.unpack("<II",f.read(8))
        if marker!=4 or not 8<=header_size<=16*1024*1024:raise ValueError()
        header=f.read(header_size)
        if len(header)!=header_size:raise ValueError()
        n=struct.unpack("<I",header[4:8])[0]
        if not 0<n<=header_size-8:raise ValueError()
        item=json.loads(header[8:8+n])["files"]["package.json"]
        offset=int(item["offset"]);size=int(item["size"])
        if offset<0 or not 0<size<=1024*1024 or 8+header_size+offset+size>p.stat().st_size:raise ValueError()
        f.seek(8+header_size+offset)
        data=json.loads(f.read(size))
        if data.get("name")!="antigravity" or data.get("productName")!="Antigravity":raise ValueError()
        v=data["version"]
        if not isinstance(v,str) or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+",v):raise ValueError()
        print(v)
except (OSError,ValueError,KeyError,TypeError,struct.error):
    sys.exit(1)
' "$1" 2>/dev/null
}
linux_session_conflicts() {
  local p state cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
  # Inspect names, never print environment values. The user manager may not
  # exist in non-systemd desktop sessions or a headless shell.
  if command -v systemctl >/dev/null 2>&1;then
    state="$(timeout 3s systemctl --user show-environment 2>/dev/null | /usr/bin/awk -F= '$1 ~ /^AGY_LLM_GATEWAY_/ || $1=="GEMINI_HOME" {found=1} END {if(found)print "conflict"}')" || state=""
    [[ "$state" != conflict ]] || { mac_fail 'Linux 用户会话存在外来网关或 GEMINI_HOME 设置，未覆盖。';return 1; }
  fi
  # Only known environment sources; no recursive home-directory search.
  for p in /etc/environment /etc/environment.d/*.conf /usr/lib/environment.d/*.conf /usr/local/lib/environment.d/*.conf \
    /etc/profile /etc/profile.d/*.sh "$HOME/.pam_environment" "$HOME/.xprofile" "$HOME/.xsessionrc" \
    "$cfg"/environment.d/*.conf "$cfg"/plasma-workspace/env/*.sh "$cfg"/fish/conf.d/*.fish;do
    [[ -f "$p" && "$p" != "$cli_fish" ]] || continue
    if /usr/bin/grep -Eq 'AGY_LLM_GATEWAY_|GEMINI_HOME' "$p";then
      mac_fail "检测到外来 Linux 会话设置：${p}。未改动。";return 1
    fi
  done
}
mac_clients() {
  local app cli ver bundle
  app_path=""
  if [[ "$system" = Darwin && "$action" = connect ]]; then :
  elif [[ -f "$native_meta" ]];then app_path="$(mac_json app-path "$native_meta")" || return 1
  elif [[ -f "$profile" ]];then app_path="$(mac_json app-path "$profile")" || return 1;fi
  if app="$(find_app)"; then
    if [[ "$system" = Darwin ]];then
      bundle="${app%/Contents/MacOS/*}"
      [[ "$bundle" != "$app" ]] || return 1
      ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist" 2>/dev/null)" || return 1
    else
      ver="$(linux_app_version "$app")" || { mac_fail '无法读取官方 App 版本，请确认完整解压了新版 Antigravity。';return 1; }
    fi
    mac_ver_at_least "$ver" 2.37.0 || { mac_fail '请先将 Antigravity App 更新到 2.37.0 或更新版本。配置没有改动。'; return 1; }
    app_path="$app"
  elif [[ -n "$explicit" ]]; then mac_fail '未找到指定的官方 Antigravity App。配置没有改动。'; return 1
  elif [[ "$system" = Linux ]];then app_path="";fi
  cli_path=""
  if cli="$(find_cli)"; then
    ver="$("$cli" --version 2>/dev/null)" || return 1
    mac_ver_at_least "$ver" 1.5.22 || { mac_fail '请先将 Antigravity CLI 更新到 1.5.22 或更新版本。配置没有改动。'; return 1; }
    cli_path="$cli"
  fi
  if [[ "$action" = cli && -z "$cli_path" ]]; then mac_fail '未找到官方 CLI，请安装 agy 后重试。'; return 1; fi
  if [[ "$system" = Linux && -z "$app_path" && -z "$cli_path" && -z "$explicit" && "$action" = connect ]];then
    # Preserve the existing manual path entry for archive installations.
    if ! { exec 3</dev/tty; } 2>/dev/null;then mac_fail '未找到 Antigravity App 或 CLI，请用 --app 指定已解压的 App 路径。';return 1;fi
    printf '未在常用目录找到 App。请输入官方 App 解压后的文件夹路径：' >&2
    IFS= read -r -u 3 explicit || return 1
    [[ -n "$explicit" ]] || return 1
    mac_clients;return
  fi
  [[ -n "$app_path" || -n "$cli_path" ]] || { mac_fail '请先安装新版 Antigravity App 或 CLI。配置没有改动。'; return 1; }
}
mac_not_running() {
  if [[ "$system" = Linux ]];then
    local name pid state exe installed flag first
    installed="$(find_cli || true)"
    [[ -z "$installed" ]] || installed="$(readlink -f -- "$installed" 2>/dev/null || true)"
    for name in Antigravity antigravity agy;do
      for pid in $(/usr/bin/pgrep -u "$(id -u)" -x "$name" 2>/dev/null || true);do
        state="$(/bin/ps -p "$pid" -o stat= 2>/dev/null || true)"
        # A reaped/exited or zombie process cannot write the native file.
        [[ -n "$state" && "$state" != Z* ]] || continue
        # Official Linux CLI 1.5.22 can leave its background software updater
        # alive after a conversation exits. Only ignore this exact mode when
        # the executable is the detected CLI, never ignore an App or a session.
        exe="$(readlink -f -- "/proc/$pid/exe" 2>/dev/null || true)"
        if [[ -n "$installed" && "$exe" = "$installed" ]];then
          first="";flag=""
          if { IFS= read -r -d "" first && IFS= read -r -d "" flag; } < "/proc/$pid/cmdline" 2>/dev/null;then
            [[ "$flag" != --bg-updater ]] || continue
          fi
        fi
        mac_fail '请完全退出 Antigravity App 及正在运行的 agy 后再试。配置没有改动。';return 1
      done
    done
    return 0
  fi
  if /usr/bin/pgrep -u "$(id -u)" -x Antigravity >/dev/null 2>&1 ||
     /usr/bin/pgrep -u "$(id -u)" -x antigravity >/dev/null 2>&1 ||
     /usr/bin/pgrep -u "$(id -u)" -x agy >/dev/null 2>&1; then
    mac_fail '请彻底退出 Antigravity App（Cmd-Q）及正在运行的 agy 后再试。配置没有改动。'
    return 1
  fi
}

# JSON manipulation is pure data processing. All arguments are paths/modes or
# fingerprints; key input is stdin. No file content or key is reported on error.
# Linux uses the already-required system Python 3. The transaction and all
# ownership/legacy handling are shared with the Mac backend.
linux_json() {
  python3 -c '
import json, re, sys
from pathlib import Path
def require(ok):
    if not ok: raise ValueError("conflict")
def unique(pairs):
    result={}
    for k,v in pairs:
        require(k not in result)
        result[k]=v
    return result
def read(p):
    value=json.loads(Path(p).read_text(encoding="utf-8"),object_pairs_hook=unique,parse_constant=lambda _:require(False))
    require(isinstance(value,dict))
    return value
def emit(value, compact=False):
    print(json.dumps(value,ensure_ascii=False,allow_nan=False,sort_keys=compact,
                     separators=(",",":") if compact else None,indent=None if compact else 2))
def valid_model(v):
    return isinstance(v,str) and re.fullmatch(r"gemini-[a-z0-9][a-z0-9.-]*",v) and not re.search(r"image|embedding|audio|tts|live|robotics",v)
def valid_key(v):
    return isinstance(v,str) and re.fullmatch(r"sk-[A-Za-z0-9_-]+",v)
def field(o,k):
    return {"present":True,"value":o[k]} if k in o else {"present":False}
def models(c):
    m=c.get("models",{})
    require(isinstance(m,dict))
    return m
try:
    a=sys.argv[1:];mode=a[0];c=read(a[1])
    if mode=="app-path":
        print(c.get("appPath","") if isinstance(c.get("appPath",""),str) else "")
    elif mode=="legacy-file":
        require("gateway" not in c);print("ok")
    elif mode=="legacy-profile":
        require(set(c)<= {"key","models","appPath","name"} and valid_key(c.get("key"))
                and isinstance(c.get("models"),list) and c["models"] and all(valid_model(v) for v in c["models"]))
        print("ok")
    elif mode=="hash-input":
        m=models(c);emit({"gateway":field(c,"gateway"),"defaultModelId":field(m,"defaultModelId"),"list":field(m,"list")},True)
    elif mode=="extract":
        if c[a[2]] is not None:emit(c[a[2]])
    elif mode=="stamp":
        c["fingerprint"]=a[2];emit(c)
    else:
        meta=read(a[2]);fp=a[3];existed=a[4]=="1";managed=a[5]=="1";url=a[6];m=models(c)
        require("caCertPath" not in c and "listSource" not in m)
        if managed:
            g=c.get("gateway")
            require(meta.get("version")==1 and isinstance(meta.get("fingerprint"),str) and re.fullmatch(r"[0-9a-f]{64}",meta["fingerprint"])
                and meta["fingerprint"]==fp and isinstance(meta.get("previous"),dict)
                and type(meta.get("createdConfig")) is bool and type(meta.get("createdModels")) is bool
                and isinstance(g,dict) and g.get("enabled") is True and g.get("url")==url
                and g.get("wireProtocol")=="genai" and valid_key(g.get("apiKey")))
            for k in ("defaultModelId","list"):
                f=meta["previous"].get(k)
                require(isinstance(f,dict) and type(f.get("present")) is bool and (not f["present"] or "value" in f))
        else:
            require("gateway" not in c)
        if mode=="status":
            print("connected" if managed else "none")
        elif mode=="restore":
            if not managed:
                emit({"config":c,"meta":None,"keepConfig":True})
            else:
                del c["gateway"]
                for k in ("defaultModelId","list"):
                    old=meta["previous"][k]
                    if old["present"]:m[k]=old["value"]
                    else:m.pop(k,None)
                if meta["createdModels"] and not m:c.pop("models",None)
                emit({"config":None if meta["createdConfig"] and not c else c,"meta":None,"keepConfig":False})
        else:
            require(mode=="connect")
            lines=sys.stdin.read().splitlines()
            require(len(lines)==2)
            key=lines[0];ids=lines[1].split(",")
            require(valid_key(key) and ids and all(valid_model(v) for v in ids))
            if not managed:
                require("defaultModelId" not in m or isinstance(m["defaultModelId"],str) and re.fullmatch(r"[-A-Za-z0-9._/]+",m["defaultModelId"]))
                allowed={"modelId","displayName","provider","maxTokens","maxOutputTokens","supportsImages","supportsPdf","supportsVideo","supportsThinking","thinkingBudget"}
                require("list" not in m or isinstance(m["list"],list) and all(isinstance(v,dict) and set(v)<=allowed and all(type(w) in (str,int,float,bool) for w in v.values()) for v in m["list"]))
                meta={"version":1,"createdConfig":not existed,"createdModels":"models" not in c,
                      "previous":{"defaultModelId":field(m,"defaultModelId"),"list":field(m,"list")}}
            if len(a)>7 and a[7]:meta["appPath"]=a[7]
            c["gateway"]={"enabled":True,"url":url,"apiKey":key,"wireProtocol":"genai"}
            m.update(defaultModelId=ids[0],list=[{"modelId":v} for v in ids]);c["models"]=m
            emit({"config":c,"meta":meta,"keepConfig":False})
except (OSError,ValueError,TypeError,KeyError,IndexError,UnicodeError):
    sys.exit(1)
' "$@" 2>/dev/null || { mac_fail '配置文件无法读取或存在冲突，未覆盖。';return 1; }
}

mac_json() {
  if [[ "$system" = Linux ]];then linux_json "$@";return;fi
  /usr/bin/osascript -l JavaScript -e '
ObjC.import("Foundation");
function run(argv) {
  var mode=argv[0], own=function(o,k){return Object.prototype.hasOwnProperty.call(o,k);};
  function obj(v){return v!==null&&typeof v==="object"&&!Array.isArray(v);}
  function fail(){throw Error("配置文件内容无效或存在外来配置，未覆盖。");}
  function text(p){var v=$.NSString.stringWithContentsOfFileEncodingError($(p),$.NSUTF8StringEncoding,null);if(!v||v.isNil())fail();return ObjC.unwrap(v);}
  // JSON.parse alone accepts duplicate keys. Reject ambiguity before merging.
  function strict(s) {
    var p=0;
    function ws(){while(p<s.length&&/\s/.test(s[p]))p++;}
    function str(){var a=p++;while(p<s.length){var c=s[p++];if(c==="\\"){p++;continue;}if(c==="\"")return JSON.parse(s.slice(a,p));}fail();}
    function value(){ws();var c=s[p];if(c==="{"){p++;ws();var seen=Object.create(null);if(s[p]==="}"){p++;return;}while(true){ws();if(s[p]!=="\"")fail();var k=str();if(own(seen,k))fail();seen[k]=true;ws();if(s[p++]!==":")fail();value();ws();if(s[p]==="}"){p++;return;}if(s[p++]!==",")fail();}}
      if(c==="["){p++;ws();if(s[p]==="]"){p++;return;}while(true){value();ws();if(s[p]==="]"){p++;return;}if(s[p++]!==",")fail();}}
      if(c==="\""){str();return;}var m=s.slice(p).match(/^(?:true|false|null|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)/);if(!m)fail();p+=m[0].length;}
    value();ws();if(p!==s.length)fail();var v=JSON.parse(s);if(!obj(v))fail();return v;
  }
  function read(p){return strict(text(p));}
  function sorted(v){if(Array.isArray(v))return v.map(sorted);if(obj(v)){var o=Object.create(null);Object.keys(v).sort().forEach(function(k){o[k]=sorted(v[k]);});return o;}return v;}
  function field(o,k){return own(o,k)?{present:true,value:o[k]}:{present:false};}
  function validModel(v){return typeof v==="string"&&/^gemini-[a-z0-9][a-z0-9.-]*$/.test(v)&&!/image|embedding|audio|tts|live|robotics/.test(v);}
  function nativeModels(c){if(own(c,"models")&&!obj(c.models))fail();return c.models||{};}
  if(mode==="app-path"){var p=read(argv[1]);return typeof p.appPath==="string"?p.appPath:"";}
  if(mode==="legacy-file"){var p=read(argv[1]);if(own(p,"gateway"))fail();return "ok";}
  if(mode==="legacy-profile"){var p=read(argv[1]);if(Object.keys(p).some(function(k){return ["key","models","appPath","name"].indexOf(k)<0;})||!/^[A-Za-z0-9_-]{16,128}$/.test(p.key)||!Array.isArray(p.models)||!p.models.length||!p.models.every(validModel))fail();return "ok";}
  if(mode==="hash-input"){
    var c=read(argv[1]),m=nativeModels(c);
    return JSON.stringify(sorted({gateway:field(c,"gateway"),defaultModelId:field(m,"defaultModelId"),list:field(m,"list")}));
  }
  if(mode==="extract"){var p=read(argv[1]);return p[argv[2]]===null?"":JSON.stringify(p[argv[2]],null,2);}
  if(mode==="stamp"){var p=read(argv[1]);p.fingerprint=argv[2];return JSON.stringify(p,null,2);}
  var c=read(argv[1]),meta={},fp=argv[3],existed=argv[4]==="1",hasMeta=argv[5]==="1",m=nativeModels(c);
  // A previous helper record is needed for restore, never for a new import.
  // Keep a previous provider as a whole so that its address and API key
  // cannot be accidentally combined with ours during a restore.
  var recordPresent=hasMeta,ours=obj(c.gateway)&&typeof c.gateway.url==="string"&&c.gateway.url.replace(/\/+$/,"")===argv[6];
  if(hasMeta){
    try{
      meta=read(argv[2]);
      if(meta.version!==1||!/^([0-9a-f]{64})$/.test(meta.fingerprint)||!obj(meta.previous)||typeof meta.createdConfig!=="boolean"||typeof meta.createdModels!=="boolean")fail();
      if(mode!=="connect"&&(meta.fingerprint!==fp||!ours||c.gateway.enabled!==true||c.gateway.wireProtocol!=="genai"||!/^[A-Za-z0-9_-]{16,128}$/.test(c.gateway.apiKey)))fail();
      ["defaultModelId","list"].forEach(function(k){var f=meta.previous[k];if(!obj(f)||typeof f.present!=="boolean"||(f.present&&!own(f,"value")))fail();});
    } catch(e) {
      if(mode!=="connect")throw e;
      hasMeta=false;meta={};
    }
  } else if(own(c,"gateway")&&mode!=="connect")fail();
  if(mode!=="connect"&&(own(c,"caCertPath")||own(m,"listSource")))fail();
  if(mode==="status"){return hasMeta?"connected":"none";}
  if(mode==="restore"){
    if(!hasMeta)return JSON.stringify({config:c,meta:null,keepConfig:true});
    if(meta.previous.gateway && meta.previous.gateway.present)c.gateway=meta.previous.gateway.value;else delete c.gateway;
    if(meta.previous.caCertPath && meta.previous.caCertPath.present)c.caCertPath=meta.previous.caCertPath.value;
    if(meta.previous.listSource && meta.previous.listSource.present)m.listSource=meta.previous.listSource.value;
    ["defaultModelId","list"].forEach(function(k){var old=meta.previous[k];if(old.present)m[k]=old.value;else delete m[k];});
    if(meta.createdModels&&Object.keys(m).length===0)delete c.models;else c.models=m;
    return JSON.stringify({config:meta.createdConfig&&Object.keys(c).length===0?null:c,meta:null,keepConfig:false});
  }
  if(mode!=="connect")fail();
  var input=ObjC.unwrap($.NSString.alloc.initWithDataEncoding($.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile,$.NSUTF8StringEncoding)).split("\n");
  var key=input[0],ids=input[1]?input[1].split(","):[];
  if(!/^[A-Za-z0-9_-]{16,128}$/.test(key)||!ids.every(validModel))fail();
  if(!hasMeta){
    var capture=!recordPresent&&!ours&&(!obj(c.gateway)||c.gateway.apiKey!==key);
    var prior=capture?m:{},source=capture?c:{};
    meta={version:1,createdConfig:!existed,createdModels:!own(c,"models"),previous:{
      gateway:field(source,"gateway"),caCertPath:field(source,"caCertPath"),listSource:field(prior,"listSource"),
      defaultModelId:field(prior,"defaultModelId"),list:field(prior,"list")}};
  }
  var old=meta.previous.gateway;
  if(old&&old.present&&obj(old.value)&&(old.value.apiKey===key||old.value.url===argv[6]))meta.previous.gateway={present:false};
  if(argv[7])meta.appPath=argv[7];
  delete c.caCertPath; delete m.listSource;
  c.gateway={enabled:true,url:argv[6],apiKey:key,wireProtocol:"genai"};
  if(ids.length){m.defaultModelId=ids[0];m.list=ids.map(function(id){return {modelId:id};});}
  else {delete m.defaultModelId;delete m.list;}
  if(Object.keys(m).length)c.models=m;else delete c.models;
  return JSON.stringify({config:c,meta:meta,keepConfig:false});
}' "$@" 2>/dev/null || { mac_fail '配置文件无法读取或存在冲突，未覆盖。';return 1; }
}
mac_digest() {
  if [[ "$system" = Darwin ]];then mac_json hash-input "$1" | /usr/bin/shasum -a 256 | /usr/bin/awk '{print $1}'
  else mac_json hash-input "$1" | /usr/bin/sha256sum | /usr/bin/awk '{print $1}';fi
}

# A legacy file is ours only if all lines are the exact generated shape.
# Do not source a file to identify it. Permit migration of an inherited
# four-variable environment only when it exactly matches one owned legacy file.
mac_legacy_env() {
  local path="$1" kind="$2" line n=0 u="" k="" w="" m="" seenpath=0
  [[ -e "$path" || -L "$path" ]] || return 0
  mac_owned_path "$path" file || return 1
  if [[ "$kind" = fish ]] && /usr/bin/diff -q "$path" <(printf '%s\n' '# UseGoodAI CLI PATH (no gateway settings)' 'fish_add_path --path "$HOME/.local/bin"') >/dev/null;then return 0;fi
  [[ "$(head -n 1 "$path")" = "$cli_marker" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n+1)); [[ "$n" = 1 ]] && continue
    if [[ "$kind" = fish ]]; then
      case "$line" in
        'set -gx AGY_LLM_GATEWAY_URL '*) [[ -z "$u" ]]||return 1;u="${line#set -gx AGY_LLM_GATEWAY_URL }";;
        'set -gx AGY_LLM_GATEWAY_API_KEY '*) [[ -z "$k" ]]||return 1;k="${line#set -gx AGY_LLM_GATEWAY_API_KEY }";;
        'set -gx AGY_LLM_GATEWAY_WIRE_PROTOCOL '*) [[ -z "$w" ]]||return 1;w="${line#set -gx AGY_LLM_GATEWAY_WIRE_PROTOCOL }";;
        'set -gx AGY_LLM_GATEWAY_MODELS '*) [[ -z "$m" ]]||return 1;m="${line#set -gx AGY_LLM_GATEWAY_MODELS }";;
        'fish_add_path --path "$HOME/.local/bin"') [[ "$seenpath" = 0 ]]||return 1;seenpath=1;;
        *) return 1;;
      esac
    else
      case "$line" in
        'export AGY_LLM_GATEWAY_URL='*) [[ -z "$u" ]]||return 1;u="${line#export AGY_LLM_GATEWAY_URL=}";;
        'export AGY_LLM_GATEWAY_API_KEY='*) [[ -z "$k" ]]||return 1;k="${line#export AGY_LLM_GATEWAY_API_KEY=}";;
        'export AGY_LLM_GATEWAY_WIRE_PROTOCOL='*) [[ -z "$w" ]]||return 1;w="${line#export AGY_LLM_GATEWAY_WIRE_PROTOCOL=}";;
        'export AGY_LLM_GATEWAY_MODELS='*) [[ -z "$m" ]]||return 1;m="${line#export AGY_LLM_GATEWAY_MODELS=}";;
        'export PATH="$HOME/.local/bin:$PATH"') [[ "$seenpath" = 0 ]]||return 1;seenpath=1;;
        *) return 1;;
      esac
    fi
  done < "$path"
  # Older Bash writers used printf %q, which can escape commas in lists.
  if [[ "$kind" = bash ]]; then m="${m//\\,/,}"; fi
  [[ "$u" = "$BASE_URL" && "$k" =~ ^[A-Za-z0-9_-]{16,128}$ && "$w" = genai && "$m" =~ ^gemini-[a-z0-9.,-]+$ ]] || return 1
  if [[ "${AGY_LLM_GATEWAY_URL:-}" = "$u" && "${AGY_LLM_GATEWAY_API_KEY:-}" = "$k" && "${AGY_LLM_GATEWAY_WIRE_PROTOCOL:-}" = "$w" && "${AGY_LLM_GATEWAY_MODELS:-}" = "$m" ]]; then mac_legacy_match=1; fi
  if [[ "$seenpath" = 1 ]]; then
    if [[ "$kind" = fish ]];then mac_keep_fish_path=1;else mac_keep_path=1;fi
  fi
  mac_legacy_files+=("$path")
}
# Keep unrelated shell startup code byte-for-byte. Only pause complete,
# literal gateway assignments. Never run a user's shell during setup.
mac_rc_stage() {
  # An if/then or a loop cannot be empty in Bash. Leave a real no-op
  # (also valid in Zsh and fish) without evaluating the saved command.
  local line nl candidate value paused='true # UseGoodAI paused: ' prior='# UseGoodAI paused: '
  local assignment='^[[:space:]]*(export[[:space:]]+)?AGY_LLM_GATEWAY_[A-Z_]+=(.*)$'
  local fish='^[[:space:]]*set[[:space:]]+-[gx]+[[:space:]]+AGY_LLM_GATEWAY_[A-Z_]+[[:space:]]+(.+)$'
  local literal='^([A-Za-z0-9_./@,:?%+=-]*|"[^"$`\\]*"|'\''[^'\'']*'\'')[[:space:]]*(#.*)?$'
  while :; do
    nl=$'\n'
    if ! IFS= read -r line;then [[ -n "$line" ]] || break;nl="";fi
    [[ "$line" != "$cli_hook" ]] || continue
    candidate="$line"
    if [[ "$line" = "$paused"* ]];then candidate="${line#"$paused"}"
    elif [[ "$line" = "$prior"* ]];then candidate="${line#"$prior"}";fi
    if [[ "$candidate" =~ $assignment || "$candidate" =~ $fish ]]; then
      value="${BASH_REMATCH[${#BASH_REMATCH[@]}-1]}"
      if [[ ! "$value" =~ $literal ]];then return 1;fi
      if [[ "$mode" = connect ]];then line="$paused$candidate";else line="$candidate";fi
    elif [[ "$candidate" = *AGY_LLM_GATEWAY_* && ! "$candidate" =~ ^[[:space:]]*# ]];then
      return 1
    fi
    printf '%s%s' "$line" "$nl" || return 1
  done
}
mac_preflight() {
  local p rc n val
  [[ -z "${GEMINI_HOME:-}" ]] || { mac_fail '检测到自定义 GEMINI_HOME，未覆盖。'; return 1; }
  local parents=()
  if [[ "$system" = Darwin ]];then parents=("$HOME/Library/Application Support/UseGoodAI")
  else
    [[ "${XDG_CONFIG_HOME:-$HOME/.config}" = /* ]] || { mac_fail 'XDG_CONFIG_HOME 必须为绝对路径，未改动。';return 1; }
    parents=("$HOME" "${XDG_CONFIG_HOME:-$HOME/.config}" "$(dirname "$profile_dir")")
  fi
  for p in "$HOME/.gemini" "$HOME/.gemini/config" "${parents[@]}" "$profile_dir"; do
    mac_safe_existing "$p" dir || { mac_fail '配置目录所有者、链接或权限不安全，未改动。'; return 1; }
  done
  for p in "$native_config" "$native_meta" "$profile"; do
    mac_safe_existing "$p" file || { mac_fail '配置文件所有者、链接或权限不安全，未改动。'; return 1; }
  done
  if [[ -e "$native_meta" && ! ( "$system" = Darwin && ( "$action" = connect || "$action" = cli ) ) ]]; then
    [[ "$(native_stat mode "$native_meta")" = 600 && -f "$native_config" && "$(native_stat mode "$native_config")" = 600 ]] || { mac_fail '受管配置缺失或权限不是 600，请先检查配置。'; return 1; }
  fi
  local admin
  if [[ "$system" = Darwin ]];then admin='/Library/Application Support/Antigravity/admin_settings.json'
  else admin='/etc/antigravity/admin_settings.json';fi
  if [[ -e "$admin" || -L "$admin" ]];then
    mac_fail '检测到管理员 Antigravity 配置，未覆盖。';return 1
  fi
  if [[ "$system" = Linux && ( -e "$HOME/.antigravity/settings.json" || -L "$HOME/.antigravity/settings.json" ) ]]; then
    mac_json legacy-file "$HOME/.antigravity/settings.json" >/dev/null 2>&1 || { mac_fail '检测到旧版或外部用户网关配置，未覆盖。';return 1; }
  fi
  mac_legacy_files=(); mac_rc_files=(); mac_legacy_match=0;mac_keep_path=0;mac_keep_fish_path=0
  if [[ -f "$profile" ]]; then
    [[ "$system" = Darwin && ( "$action" = connect || "$action" = cli ) ]] || mac_json legacy-profile "$profile" >/dev/null 2>&1 || { mac_fail '原助手接入记录无法识别，未改动。';return 1; }
    mac_legacy_files+=("$profile")
  fi
  mac_legacy_env "$cli_env" bash && mac_legacy_env "$cli_fish" fish || { mac_fail '原 CLI 配置存在外部修改，未覆盖。';return 1; }
  for rc in "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile" "${ZDOTDIR:-$HOME}/.zshrc" "${ZDOTDIR:-$HOME}/.zprofile" "${ZDOTDIR:-$HOME}/.zshenv" "${ZDOTDIR:-$HOME}/.zlogin" "${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish"; do
    [[ -f "$rc" ]] || continue
    local change=0
    if [[ "$system" = Darwin ]];then
      if /usr/bin/grep -E '^[[:space:]]*[^#[:space:]].*AGY_LLM_GATEWAY_|^[[:space:]]*AGY_LLM_GATEWAY_' "$rc" |
          /usr/bin/grep -Ev '^true # UseGoodAI paused: ' >/dev/null;then
        [[ "$action" = connect || "$action" = cli ]] || { mac_fail "终端网关设置尚未更新，请重新接入。";return 1; }
        change=1
      elif [[ "$action" = restore ]] && /usr/bin/grep -Eq '^(true )?# UseGoodAI paused: ' "$rc";then change=1;fi
    elif /usr/bin/grep -Eq 'AGY_LLM_GATEWAY_|GEMINI_HOME' "$rc";then mac_fail "检测到外来终端网关设置：${rc}。未改动。";return 1;fi
    if [[ "$change" = 1 ]] || /usr/bin/grep -Fxq -- "$cli_hook" "$rc"; then
      mac_owned_path "$rc" file || { mac_fail '原终端配置文件权限或链接不安全，未改动。';return 1; }
      mac_rc_files+=("$rc")
    fi
  done
  for n in $(compgen -e); do
    if [[ "$system" = Darwin && ( "$action" = connect || "$action" = cli ) ]];then break;fi
    case "$n" in
      AGY_LLM_GATEWAY_URL|AGY_LLM_GATEWAY_API_KEY|AGY_LLM_GATEWAY_WIRE_PROTOCOL|AGY_LLM_GATEWAY_MODELS)
        [[ "$mac_legacy_match" = 1 ]] || { mac_fail "当前终端有外来 ${n}，未覆盖。";return 1; };;
      AGY_LLM_GATEWAY_*) mac_fail "当前终端有外来 ${n}，未覆盖。";return 1;;
    esac
  done
  mac_session_names=(); mac_session_values=()
  if [[ "$system" = Darwin ]];then
    for n in URL API_KEY WIRE_PROTOCOL MODELS CA_CERT HEADERS PROXY_URL ROUTE_WEB_FETCH; do
      val="$(/bin/launchctl getenv "AGY_LLM_GATEWAY_$n" 2>/dev/null || true)"
      [[ -n "$val" ]] || continue
      [[ "$action" = connect || "$action" = cli ]] || { mac_fail "图形会话网关设置尚未更新，请重新接入。";return 1; }
      mac_session_names+=("AGY_LLM_GATEWAY_$n");mac_session_values+=("$val")
    done
  else
    linux_session_conflicts || return 1
  fi
}

# Small multi-file transaction. Staged copies live in a private, short-lived
# directory. Session backups stay private and survive a failed clear and retry.
# Each write uses same-directory rename,
# compare-before-write, and verified rollback of our own completed changes.
mac_tx_add() {
  local path="$1" i
  for i in "${!tx_paths[@]}"; do [[ "${tx_paths[i]}" != "$path" ]] || { tx_index="$i";return; }; done
  i=${#tx_paths[@]};tx_index="$i";tx_paths[i]="$path";tx_kind[i]=keep
  if [[ -e "$path" || -L "$path" ]]; then
    mac_owned_path "$path" file || return 1
    /bin/cp -p "$path" "$txn/old.$i" || return 1
    tx_exists[i]=1;tx_mode[i]="$(native_stat mode "$path")"
  else tx_exists[i]=0;tx_mode[i]=600; fi
}
mac_tx_same() {
  local i="$1" path="${tx_paths[$1]}"
  if [[ "${tx_exists[i]}" = 1 ]]; then
    mac_owned_path "$path" file && [[ "$(native_stat mode "$path")" = "${tx_mode[i]}" ]] && /usr/bin/cmp -s "$path" "$txn/old.$i"
  else [[ ! -e "$path" && ! -L "$path" ]]; fi
}
mac_tx_write() {
  local path="$1" source="$2" mode="$3" tmp
  mac_owned_path "$(dirname "$path")" dir || return 1
  tmp="$(mktemp "$(dirname "$path")/.usegoodai-agy.XXXXXX")" || return 1
  if /bin/cp "$source" "$tmp" && chmod "$mode" "$tmp" && /bin/mv -f "$tmp" "$path"; then return 0; fi
  /bin/rm -f "$tmp";return 1
}
mac_tx_rollback() {
  local i path ok=0
  for ((i=${#tx_done[@]}-1;i>=0;i--)); do
    local j="${tx_done[i]}";path="${tx_paths[j]}"
    if [[ "${tx_kind[j]}" = delete ]]; then [[ ! -e "$path" && ! -L "$path" ]] || { ok=1;continue; }
    else /usr/bin/cmp -s "$path" "$txn/new.$j" || { ok=1;continue; };fi
    if [[ "${tx_exists[j]}" = 1 ]]; then mac_tx_write "$path" "$txn/old.$j" "${tx_mode[j]}" || ok=1
    else /bin/rm -f "$path" || ok=1;fi
  done
  return "$ok"
}
mac_tx_cleanup() {
  local code=$? f
  set +e
  if [[ "$tx_success" != 1 && "${#tx_done[@]}" -gt 0 ]]; then
    if ! mac_tx_rollback; then
      printf '配置回退未完成；私有恢复资料保留：%s。请联系支持。\n' "$txn" >&2
      trap - EXIT;exit 1
    fi
  fi
  for f in "$txn"/*; do [[ ! -e "$f" ]] || /bin/rm -f "$f";done
  /bin/rmdir "$txn"
  /bin/rm -f "$lockdir/pid";/bin/rmdir "$lockdir"
  return "$code"
}
mac_tx_commit() {
  local i path
  for i in "${!tx_paths[@]}"; do mac_tx_same "$i" || return 1;done
  mac_not_running || return 1
  for i in "${!tx_paths[@]}"; do
    path="${tx_paths[i]}";[[ "${tx_kind[i]}" != keep ]] || continue
    mac_tx_same "$i" || return 1
    if [[ "${tx_kind[i]}" = delete ]]; then /bin/rm -f "$path" || return 1
    else mac_tx_write "$path" "$txn/new.$i" "${tx_target_mode[i]}" || return 1;fi
    tx_done+=("$i")
  done
  for i in "${tx_done[@]}"; do
    path="${tx_paths[i]}"
    if [[ "${tx_kind[i]}" = delete ]]; then [[ ! -e "$path" && ! -L "$path" ]] || return 1
    else [[ "$(native_stat mode "$path")" = "${tx_target_mode[i]}" ]] && /usr/bin/cmp -s "$path" "$txn/new.$i" || return 1;fi
  done
  # Do this last. Do not copy a previous credential into process arguments.
  for i in "${!mac_session_names[@]}";do
    local n="${mac_session_names[i]}"
    [[ "$(/bin/launchctl getenv "$n" 2>/dev/null)" = "${mac_session_values[i]}" ]] || return 1
  done
  for n in "${mac_session_names[@]}"; do
    if ! /bin/launchctl unsetenv "$n" || [[ -n "$(/bin/launchctl getenv "$n" 2>/dev/null || true)" ]];then
      mac_fail '临时网关设置未能全部清除，请重新启动 Mac 后再接入。'
      return 1
    fi
  done
  tx_success=1
}
mac_lock() {
  mkdir -p "$profile_dir" "$HOME/.gemini/config"
  mac_owned_path "$profile_dir" dir && mac_owned_path "$HOME/.gemini/config" dir || return 1
  lockdir="$profile_dir/native.lock"
  if ! mkdir "$lockdir" 2>/dev/null; then
    local pid=""
    if mac_owned_path "$lockdir" dir && mac_owned_path "$lockdir/pid" file; then
      pid="$(cat "$lockdir/pid")"
      if [[ "$pid" =~ ^[1-9][0-9]+$ ]] && ! kill -0 "$pid" 2>/dev/null; then
        local orphan
        for orphan in "$profile_dir"/.native-transaction.*; do
          [[ ! -e "$orphan" ]] || { mac_fail '检测到未完成的配置事务，请联系支持。';return 1; }
        done
        /bin/rm -f "$lockdir/pid"; /bin/rmdir "$lockdir" || return 1;mkdir "$lockdir" 2>/dev/null || return 1
      else return 1;fi
    else return 1;fi
  fi
  printf '%s\n' "$$" > "$lockdir/pid"
}
mac_native_main() {
  local native_config="$HOME/.gemini/config/config.json" native_meta="$profile_dir/native.json"
  local mac_legacy_files mac_rc_files mac_legacy_match mac_keep_path mac_keep_fish_path
  local app_path="" cli_path="" key="" models="" response="" state fp p i plan status config_file meta_file
  # EXIT cleanup runs after this function returns, so transaction state is
  # process-local (not dynamically scoped locals). Bash 3.2 treats empty
  # arrays as unset under nounset.
  set +u
  tx_paths=(); tx_exists=(); tx_mode=(); tx_kind=(); tx_target_mode=(); tx_done=(); tx_index=0; tx_success=0
  lockdir=""; txn=""
  local from_bridge="${from_assistant:-0}"
  case "$action" in
    menu)
      printf 'Antigravity App / CLI：1. 接入/换 Key  2. 打开  3. 恢复官方登录\n请输入数字：'
      local choice;IFS= read -r choice || return 1
      case "$choice" in 1) action=connect;;2) action=open;;3) action=restore;;*) return 0;;esac;;
    cli-restore) action=restore;;
  esac
  mac_preflight || return 1
  if [[ "$action" = connect || "$action" = cli ]]; then mac_clients && mac_not_running || return 1; fi
  if [[ "$action" = restore ]]; then mac_not_running || return 1; fi
  # Read-only status does not create user files. /dev/null is not JSON, so
  # empty snapshots remain private in the short-lived test/transaction area.
  umask 077
  if [[ "$action" = status || "$action" = open ]]; then
    txn="$(mktemp -d "${TMPDIR:-/tmp}/usegoodai-agy-status.XXXXXX")"
    trap 'for x in "$txn"/*;do [[ ! -e "$x" ]]||/bin/rm -f "$x";done;/bin/rmdir "$txn"' EXIT
    config_file="$txn/config";meta_file="$txn/meta"
    [[ ! -f "$native_config" ]] && printf '{}\n' > "$config_file" || /bin/cp "$native_config" "$config_file"
    [[ ! -f "$native_meta" ]] && printf '{}\n' > "$meta_file" || /bin/cp "$native_meta" "$meta_file"
    local exists=0 managed=0;[[ ! -f "$native_config" ]] || exists=1;[[ ! -f "$native_meta" ]] || managed=1
    fp="$(mac_digest "$config_file")" || return 1
    state="$(mac_json status "$config_file" "$meta_file" "$fp" "$exists" "$managed" "$BASE_URL")" || return 1
    if [[ "$state" = connected ]]; then
      if [[ "${#mac_legacy_files[@]}" -gt 0 || "${#mac_rc_files[@]}" -gt 0 ]]; then mac_fail '存在旧助手配置，请重新接入一次以完成迁移。';return 1;fi
      if [[ "$action" = status ]]; then echo '已保存 UseGoodAI Antigravity App / CLI 配置。';return 0;fi
      mac_clients || return 1
      [[ -n "$app_path" ]] || { mac_fail 'App 未安装，CLI 可直接运行 agy。';return 1;}
      if [[ "$system" = Darwin ]];then
        /usr/bin/open -a "${app_path%/Contents/MacOS/*}" || return 1
      else
        # Compatibility only: the normal official executable needs no
        # gateway environment, wrapper, or desktop-entry replacement.
        (
          trap - EXIT INT TERM HUP
          cd "$(dirname "$app_path")" || exit 1
          exec nohup "$app_path"
        ) </dev/null >/dev/null 2>&1 &
      fi
      if [[ "$system" = Darwin ]];then echo '已请求从正常系统入口打开 Antigravity。新建对话发送“测试”。'
      else echo '已请求打开官方 Antigravity App。新建对话发送“测试”。';fi
      return 0
    fi
    if [[ "${#mac_legacy_files[@]}" -gt 0 || "${#mac_rc_files[@]}" -gt 0 ]]; then echo '检测到旧版接入，请重新接入一次。';else echo '尚未接入 UseGoodAI';fi
    [[ "$action" = status ]];return
  fi
  if [[ "$action" = connect || "$action" = cli ]]; then
    if [[ "$from_bridge" = 1 ]]; then IFS= read -r key || return 1
    elif [[ -n "${USEGOODAI_KEY:-}" ]]; then key="$USEGOODAI_KEY";unset USEGOODAI_KEY
    else
      if ! { exec 3</dev/tty; } 2>/dev/null; then mac_fail '请在终端运行接入命令并输入 Key。';return 1;fi
      # read -s turns off echo before it displays its own prompt (-p).
      IFS= read -rs -u 3 -p '请输入 Gemini 分组 API Key：' key || return 1;printf '\n' >&2
    fi
    if [[ "$system" = Darwin ]];then
      [[ "$key" =~ ^[A-Za-z0-9_-]{16,128}$ ]] || { mac_fail '请粘贴完整的 UseGoodAI 密钥，配置没有改动。';return 1; }
    else
      [[ "$key" =~ ^sk-[A-Za-z0-9_-]+$ ]] || { mac_fail '请粘贴完整的 UseGoodAI 密钥，配置没有改动。';return 1; }
    fi
    response="$(mktemp "${TMPDIR:-/tmp}/usegoodai-agy-models.XXXXXX")"
    local http_code notice="" notice_code="" limit=10
    [[ "$system" != Darwin ]] || limit=3
    models=""
    if ! http_code="$(printf 'Authorization: Bearer %s\n' "$key" | curl -q -sS --max-time "$limit" -H @- -H 'Accept: application/json' -o "$response" -w '%{http_code}' "$BASE_URL/v1beta/models" 2>/dev/null)"; then
      notice='网络异常，暂未取得 Gemini 模型列表。'
    elif [[ "$http_code" != 200 ]]; then
      if [[ "$system" = Darwin ]];then
        notice="$(json_tool notice < "$response" 2>/dev/null || true)"
        if [[ "$notice" = *$'\n'* ]];then
          notice_code="${notice%%$'\n'*}";notice="${notice#*$'\n'}"
        fi
      fi
      [[ -n "$notice" ]] || notice="暂未取得 Gemini 模型列表（HTTP ${http_code}）。"
    elif ! models="$(json_tool models < "$response" 2>/dev/null)"; then
      notice='模型列表返回异常。';models=""
    fi
    if [[ "$system" != Darwin && -z "$models" ]];then
      /bin/rm -f "$response";mac_fail "${notice}配置没有改动。";return 1
    fi
    /bin/rm -f "$response"
  fi
  mac_lock || { mac_fail '另一个接入操作正在进行或旧锁需检查，请稍后重试。';return 1; }
  txn="$(mktemp -d "$profile_dir/.native-transaction.XXXXXX")" || { /bin/rm -f "$lockdir/pid";/bin/rmdir "$lockdir";return 1; }
  trap 'mac_tx_cleanup' EXIT
  trap 'exit 130' INT TERM HUP
  mac_preflight && mac_not_running || return 1
  mac_tx_add "$native_config" || return 1;local ci="$tx_index"
  mac_tx_add "$native_meta" || return 1;local mi="$tx_index"
  config_file="$txn/config-input";meta_file="$txn/meta-input"
  if [[ "${tx_exists[ci]}" = 1 ]];then /bin/cp "$txn/old.$ci" "$config_file";else printf '{}\n' > "$config_file";fi
  if [[ "${tx_exists[mi]}" = 1 ]];then /bin/cp "$txn/old.$mi" "$meta_file";else printf '{}\n' > "$meta_file";fi
  fp="$(mac_digest "$config_file")" || return 1
  plan="$txn/plan"
  local mode="$action";[[ "$mode" != cli ]]||mode=connect
  if [[ "$mode" = connect ]]; then
    printf '%s\n%s\n' "$key" "$models" | mac_json connect "$config_file" "$meta_file" "$fp" "${tx_exists[ci]}" "${tx_exists[mi]}" "$BASE_URL" "$app_path" > "$plan" || return 1
  else
    mac_json restore "$config_file" "$meta_file" "$fp" "${tx_exists[ci]}" "${tx_exists[mi]}" "$BASE_URL" > "$plan" || return 1
  fi
  if [[ "$mode" = connect || "${tx_exists[mi]}" = 1 ]]; then
    mac_json extract "$plan" config > "$txn/new.$ci" || return 1
    if /usr/bin/grep -q '[^[:space:]]' "$txn/new.$ci";then tx_kind[ci]=write;tx_target_mode[ci]=600;else tx_kind[ci]=delete;fi
    if [[ "$mode" = connect ]];then
      mac_json extract "$plan" meta > "$txn/meta-before-stamp" || return 1
      fp="$(mac_digest "$txn/new.$ci")" || return 1
      mac_json stamp "$txn/meta-before-stamp" "$fp" > "$txn/new.$mi" || return 1
      tx_kind[mi]=write;tx_target_mode[mi]=600
    else tx_kind[mi]=delete;fi
  fi
  for p in "${mac_legacy_files[@]}"; do
    mac_tx_add "$p" || return 1
    if [[ "$p" = "$cli_fish" && "$mac_keep_fish_path" = 1 ]];then
      # Preserve only the existing PATH setup, not gateway credentials.
      printf '%s\n' '# UseGoodAI CLI PATH (no gateway settings)' 'fish_add_path --path "$HOME/.local/bin"' > "$txn/new.$tx_index"
      tx_kind[tx_index]=write;tx_target_mode[tx_index]=600
    else tx_kind[tx_index]=delete;fi
  done
  for p in "${mac_rc_files[@]}"; do
    mac_tx_add "$p" || return 1;i="$tx_index"
    if [[ "$system" = Darwin ]];then
      mac_rc_stage < "$txn/old.$i" > "$txn/new.$i" || { mac_fail "终端启动文件有无法自动更新的网关命令：$p";return 1; }
    else
      /usr/bin/grep -Fxv -- "$cli_hook" "$txn/old.$i" > "$txn/new.$i" || [[ $? = 1 ]] || return 1
    fi
    if [[ "$mac_keep_path" = 1 ]] && ! /usr/bin/grep -Fxq 'export PATH="$HOME/.local/bin:$PATH"' "$txn/new.$i";then
      printf '\n%s\n' 'export PATH="$HOME/.local/bin:$PATH"' >> "$txn/new.$i"
    fi
    tx_kind[i]=write;tx_target_mode[i]="${tx_mode[i]}"
  done
  if [[ "${#mac_session_names[@]}" -gt 0 ]];then
    # A retry can see only the remaining variables. Never replace the
    # original complete snapshot, and never pass a value to another process.
    local session_file
    session_file="$(mktemp "$profile_dir/session.backup.XXXXXX")" || { mac_fail '无法备份临时网关设置，请检查配置目录权限。';return 1; }
    if ! (for i in "${!mac_session_names[@]}";do
      printf '%s=%q\n' "${mac_session_names[i]}" "${mac_session_values[i]}" || exit 1
    done) > "$txn/session" || ! mac_tx_write "$session_file" "$txn/session" 600 ||
       ! /usr/bin/cmp -s "$txn/session" "$session_file"; then
      mac_fail '临时网关设置备份失败，请检查配置目录权限。'
      return 1
    fi
  fi
  mac_tx_commit || { mac_fail '接入配置写入失败或被其他程序修改，正在回退。';return 1; }
  if [[ "$mode" = restore ]]; then
    echo '已恢复接入前的配置文件。请完全退出 App 和整个终端，再从原入口打开。'
    for p in "$profile_dir"/session.backup "$profile_dir"/session.backup.*;do
      if [[ "$system" = Darwin && -f "$p" ]];then
        printf '接入时清除的临时网关变量未恢复。原值保存在 %s 下的 session.backup 文件中。\n' "$profile_dir"
        break
      fi
    done
  else
    echo '已保存 UseGoodAI Antigravity App / CLI 配置。App 和 CLI 共用一次接入。'
    if [[ "$from_bridge" = 1 && -n "$notice_code" ]];then echo "GATEWAY_STATUS=$notice_code";fi
    [[ -z "${notice:-}" ]] || echo "提示：$notice"
    # A legacy parent shell may still hold old values; do not inject them.
    unset AGY_LLM_GATEWAY_URL AGY_LLM_GATEWAY_API_KEY AGY_LLM_GATEWAY_WIRE_PROTOCOL AGY_LLM_GATEWAY_MODELS
    echo '请关闭整个终端程序再运行 agy；App 从原入口打开，新建对话发送“测试”。'
  fi
}

mac_native_main
exit $?
}
main "$@"
