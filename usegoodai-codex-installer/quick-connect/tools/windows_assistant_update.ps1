param([Parameter(Mandatory=$true)][string]$Exe)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class UpdateWindowMouse {
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(int flags, int x, int y, int data, UIntPtr extra);
}
'@

$program = (Resolve-Path -LiteralPath $Exe).Path
$manifestPath = [IO.Path]::ChangeExtension($program, '.json')
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$work = Join-Path $env:RUNNER_TEMP 'assistant-update-window'
$serve = Join-Path $work 'download'
$appData = Join-Path $work 'AppData'
$userProfile = Join-Path $work 'User'
$codex = Join-Path $userProfile '.codex'
New-Item -ItemType Directory -Force $serve,$appData,$codex | Out-Null
$launcher = Join-Path $work 'old-launcher.exe'
$servedManifest = Join-Path $serve ([IO.Path]::GetFileName($manifestPath))
$cache = Join-Path $appData 'UseGoodAI/QuickConnect/updates'
$newExe = Join-Path $cache "$($manifest.version)-$($manifest.sha256).exe"
$active = Join-Path $cache 'active.json'
$download = Join-Path $serve ([IO.Path]::GetFileName($program))
$originalLocalAppData = $env:LOCALAPPDATA
$originalUserProfile = $env:USERPROFILE
$originalCodexHome = $env:CODEX_HOME
$originalBrowser = $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
$auth = Join-Path $codex 'auth.json'
Copy-Item -LiteralPath 'connect/testdata/expected-config.toml' -Destination (Join-Path $codex 'config.toml')
[IO.File]::WriteAllText($auth, '{"OPENAI_API_KEY":"synthetic-codex-key"}')
$authHash = (Get-FileHash -LiteralPath $auth).Hash

function Wait-For([scriptblock]$Condition, [string]$Description) {
  $deadline = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $deadline) {
    if (& $Condition) { return }
    Start-Sleep -Milliseconds 200
  }
  throw "测试超时：$Description"
}

function Window-Process([string]$ProgramPath) {
  Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -ieq $ProgramPath -and $_.MainWindowHandle -ne [IntPtr]::Zero } |
    Select-Object -First 1
}

function Wait-UpdateExit {
  Wait-For {
    -not (Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -iin @($launcher, $newExe) })
  } '更新用例的旧启动器和新版助手均已退出'
}

function Find-Text($Process, [string]$Name) {
  if (-not $Process) { return }
  $window = [System.Windows.Automation.AutomationElement]::FromHandle($Process.MainWindowHandle)
  $condition = New-Object System.Windows.Automation.PropertyCondition ([System.Windows.Automation.AutomationElement]::NameProperty), $Name
  $window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condition)
}

. "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $work -Library
function Assert-UpdateText($Process, [string]$Text) {
  $element = Find-Text $Process $Text
  $h = $Process.MainWindowHandle
  $r = $element.Current.BoundingRectangle
  if (!$element -or $element.Current.IsOffscreen -or $r.Width -le 0 -or $r.Height -le 0 -or
      (Owner-Root ([DesktopReadyNative]::GetForegroundWindow())) -ne $h) {throw "更新提示不可见 $Text"}
  # The status can be covered while the middle of the window is clear.
  for ($x = $r.Left + 2; $x -lt $r.Right; $x += 8) {
    $point = [DesktopReadyNative+Point]::new([int]$x, [int]($r.Top + $r.Height / 2))
    if ((Owner-Root ([DesktopReadyNative]::WindowFromPoint($point))) -ne $h) {throw "更新提示被挡住 $Text"}
  }
}
function Capture-Update($Process, [string]$Name, [string]$Text, [scriptblock]$Activate=$null) {
  Assert-VisibleTarget $Process.MainWindowHandle $Name $Activate
  Assert-UpdateText $Process $Text
  Capture $Name
  Assert-UpdateText $Process $Text
}
function Click-Text($Process, [string]$Name) {
  $button = Find-Text $Process $Name
  if (-not $button) { throw "未找到按钮：$Name" }
  Assert-VisibleTarget $Process.MainWindowHandle 'updater-click'
  Click-Visible $button $Process.MainWindowHandle
  Write-Host "普通鼠标点击更新按钮：$Name"
}

$server = $null
try {
  # Compile the current updater as an older launcher and point only that
  # fixture at loopback. What it installs is the actual release EXE.
  $source = (Resolve-Path -LiteralPath 'connect/product.go').Path
  $oldProduct = Join-Path $work 'product.go'
  $overlay = Join-Path $work 'overlay.json'
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  $oldSource = [regex]::Replace([IO.File]::ReadAllText($source), '(?m)^(\s*Version\s*=\s*)"[^"]+"', '${1}"1.1.22"')
  [IO.File]::WriteAllText($oldProduct, $oldSource, $utf8)
  [IO.File]::WriteAllText($overlay, (@{Replace = @{$source = $oldProduct}} | ConvertTo-Json), $utf8)
  go build -overlay $overlay -tags desktop,production,wv2runtime.browser -ldflags '-H windowsgui -X main.assistantUpdateDownloadURL=http://127.0.0.1:19473/' -o $launcher .
  if ($LASTEXITCODE -ne 0) { throw '旧版启动器夹具构建失败' }

  # Begin with the checker's current version, then replace the loopback manifest.
  $latest = @{version='1.1.22'; size=$manifest.size; sha256=$manifest.sha256}
  [IO.File]::WriteAllText($servedManifest, ($latest | ConvertTo-Json), $utf8)
  $bytes = [IO.File]::ReadAllBytes($program)
  $bytes[0] = $bytes[0] -bxor 1
  [IO.File]::WriteAllBytes($download, $bytes)
  $serverScript = Join-Path $work 'download-server.py'
  @'
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import time

class Handler(SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path.endswith(".json"):
            time.sleep(2)
        return super().do_GET()

ThreadingHTTPServer(("127.0.0.1", 19473), Handler).serve_forever()
'@ | Set-Content -LiteralPath $serverScript -Encoding ASCII
  $server = Start-Process -FilePath 'python' -WindowStyle Hidden -ArgumentList "`"$serverScript`"" -WorkingDirectory $serve -RedirectStandardError (Join-Path $work 'download-server.log') -PassThru
  Wait-For {
    try {
      (Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 -Uri "http://127.0.0.1:19473/$([IO.Path]::GetFileName($manifestPath))").StatusCode -eq 200
    } catch { $false }
  } '模拟下载站启动'

  $env:LOCALAPPDATA = $appData
  $env:USERPROFILE = $userProfile
  $env:CODEX_HOME = $codex
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--force-renderer-accessibility'
  # An unsupported synthetic link exercises the cold-launch queue without writing credentials.
  Start-Process -FilePath $launcher -ArgumentList 'usegoodai://import?v=999&app=codex&key=sk-unsupported-update-fixture'
  Wait-For { Find-Text (Window-Process $launcher) '当前助手不支持这个导入，请下载新版助手。' } '启动时处理网站导入链接'
  Wait-For { Find-Text (Window-Process $launcher) '已接入 UseGoodAI' } '旧版读取隔离的 Codex 配置'
  $oldWindow = Window-Process $launcher
  Wait-For {
    $check = Find-Text $oldWindow '检查更新'
    $check -and $check.Current.IsEnabled
  } '自动检查完成'
  Capture-Update $oldWindow 'update-startup' '检查更新'
  Click-Text $oldWindow '检查更新'
  Wait-For { Find-Text $oldWindow '检查中…' } '显示手动检查进行中'
  $check = Find-Text $oldWindow '检查更新'
  if ($check.Current.IsEnabled) { throw '检查进行中仍可重复点击' }
  Capture-Update $oldWindow 'update-checking' '检查中…'
  Wait-For { Find-Text $oldWindow '已经是最新版 1.1.22。' } '手动检查识别当前为最新版'
  Capture-Update $oldWindow 'update-latest' '已经是最新版 1.1.22。'

  [IO.File]::WriteAllText($servedManifest, '{}', $utf8)
  Click-Text $oldWindow '检查更新'
  Wait-For { Find-Text $oldWindow '检查更新失败：助手版本信息无效' } '手动检查显示清单错误'
  Capture-Update $oldWindow 'update-check-failure' '检查更新失败：助手版本信息无效'

  Copy-Item -LiteralPath $manifestPath -Destination $servedManifest -Force
  Click-Text $oldWindow '检查更新'
  Wait-For { Find-Text $oldWindow '更新并重启' } '手动检查识别新版'
  $button = Find-Text $oldWindow '更新并重启'
  $tab = Find-Text $oldWindow 'Codex'
  if (-not $tab -or $button.Current.BoundingRectangle.Bottom -gt $tab.Current.BoundingRectangle.Top) {
    throw '新版提示未显示在页签上方的标题行'
  }
  Capture-Update $oldWindow 'update-before' '更新并重启'
  Click-Text (Window-Process $launcher) '更新并重启'
  Wait-For { Find-Text (Window-Process $launcher) '重试更新' } '校验失败后旧窗口仍可用'
  if ((Test-Path -LiteralPath $newExe) -or (Test-Path -LiteralPath $active)) { throw '损坏的更新已被缓存或激活' }

  Copy-Item -LiteralPath $program -Destination $download -Force
  Capture-Update (Window-Process $launcher) 'update-retry' '重试更新'
  Click-Text (Window-Process $launcher) '重试更新'
  Wait-For { (Test-Path -LiteralPath $active) -and (Window-Process $newExe) } '新版助手完成重启'
  if ((Get-FileHash -LiteralPath $newExe).Hash -ine $manifest.sha256) { throw '更新后的 EXE 哈希不符' }
  if ((Get-Content -LiteralPath $active -Raw | ConvertFrom-Json).version -ne $manifest.version) { throw '未激活新版' }
  if (Window-Process $launcher) { throw '旧窗口在更新后仍然存在' }
  Wait-For { Find-Text (Window-Process $newExe) '一键接入' } '新版助手接入入口可见'
  $newHandle = (Window-Process $newExe).MainWindowHandle
  $activate = { Select-HelperTaskbar $newHandle 'update' }
  Capture-Update (Window-Process $newExe) 'update-complete' '一键接入' $activate
  (Window-Process $newExe).CloseMainWindow() | Out-Null
  Wait-UpdateExit
  # The old launcher waits for the new guard, which exits only after the
  # window is ready. Killing the guard at first HWND can restart the old
  # fixture and let it receive the next test's single-instance link.
  $reopen = Start-Process -FilePath $launcher -PassThru
  Wait-For { $reopen.HasExited -and (Find-Text (Window-Process $newExe) '一键接入') } '从原 EXE 进入新版并等待页面就绪'
  if (Window-Process $launcher) { throw '重开后又回到了旧助手' }
  $reopened = Window-Process $newExe
  Capture-Update $reopened 'update-reopened' '一键接入' { Select-HelperTaskbar $reopened.MainWindowHandle 'reopened' }
  $reopened.CloseMainWindow() | Out-Null
  Wait-UpdateExit
  if ((Get-FileHash -LiteralPath $auth).Hash -ne $authHash) { throw '助手更新改写了 Codex 凭据' }
  @{version=$manifest.version; checked_on_start=$true; cold_link_handled=$true; duplicate_check_disabled=$true; latest_notice=$true; manual_manifest_failure=$true; manual_new_version=$true; update_in_title_row=$true; rejects_corruption=$true; opens_new_version=$true; old_launcher_opens_new_version=$true; codex_auth_preserved=$true; sha256=$manifest.sha256} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $work 'report.json') -Encoding UTF8
} catch {
  if ($oldWindow -and -not $oldWindow.HasExited) {
    try {
      Assert-VisibleTarget $oldWindow.MainWindowHandle 'update-test-failure'
      Capture 'update-test-failure'
      $failedWindow = [Windows.Automation.AutomationElement]::FromHandle($oldWindow.MainWindowHandle)
      $failedWindow.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition) |
        ForEach-Object { $_.Current.Name } | Set-Content -LiteralPath (Join-Path $work 'failure-names.txt') -Encoding UTF8
    } catch {}
  }
  throw
} finally {
  if ($server -and -not $server.HasExited) { Stop-Process -Id $server.Id -Force }
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -iin @($launcher, $newExe) } |
    Stop-Process -Force -ErrorAction SilentlyContinue
  $env:LOCALAPPDATA = $originalLocalAppData
  $env:USERPROFILE = $originalUserProfile
  $env:CODEX_HOME = $originalCodexHome
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $originalBrowser
}
