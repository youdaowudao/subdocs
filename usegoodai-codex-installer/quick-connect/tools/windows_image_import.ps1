param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$exePath = (Resolve-Path -LiteralPath $Exe).Path
$work = Join-Path $env:RUNNER_TEMP 'image-import-window'
$originalProfile = $env:USERPROFILE
$originalLocal = $env:LOCALAPPDATA
$profilePath = Join-Path $work '隔离 Codex'
$homePath = Join-Path $profilePath '.codex'
New-Item -ItemType Directory -Force $homePath | Out-Null
$originalHome = $env:CODEX_HOME
$originalArguments = $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
$authPath = Join-Path $homePath 'auth.json'
$toolDir = Join-Path $homePath 'tools/usegoodai-imagines-tool'
$skillPath = Join-Path $homePath 'skills/usegoodai-image-video/SKILL.md'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$manifest = Get-Content -LiteralPath (Join-Path $repo 'docs/public/install/usegoodai-imagines-tool/latest.json') -Raw | ConvertFrom-Json
$Candidate = $manifest.version
$keyPath = Join-Path $homePath 'tools/usegoodai-imagines-tool/api-key'
$log = Join-Path $work 'imports.txt'
$hold = Join-Path $work 'hold'
$link = 'usegoodai://import?v=2&app=image&key=sk-picture-test-fixture&name=fixture'
[IO.File]::WriteAllText($authPath, '{"OPENAI_API_KEY":"sk-codex-test-fixture"}')
$authHash = (Get-FileHash -LiteralPath $authPath).Hash
$gateway = $null
. "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $work -Library

function Wait-For([scriptblock]$Condition, [string]$Description, [int]$Seconds = 30) {
  $deadline = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $deadline) {
    if (& $Condition) { return }
    Start-Sleep -Milliseconds 150
  }
  Capture 'import-timeout'
  $active = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exePath })
  Write-Host "Fixture processes=$($active.Count) gatewayExited=$($gateway.HasExited) imageWritten=$(Test-Path -LiteralPath $keyPath) requests=$(Import-Count)"
  throw "测试超时：$Description"
}

function Import-Count {
  if (Test-Path -LiteralPath $log) { return @(Get-Content -LiteralPath $log).Count }
  return 0
}

function Window-Names {
  $process = Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -ieq $exePath -and $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
  if (-not $process) { return }
  $window = [System.Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
  $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    ForEach-Object { $_.Current.Name }
}

function Save-ImportScreen([string]$label) {
  $p = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exePath -and $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
  if (!$p) { throw "Missing helper $label" }
  Assert-VisibleTarget $p.MainWindowHandle "import-$label"
  Capture "import-$label"
}
function Verify-Result([int]$Count, [string]$Case) {
  Wait-For { (Import-Count) -ge $Count } "收到画图链接 $Case"
  Wait-For {
    $names = @(Window-Names)
    @($names | Where-Object { ([string]$_).Trim() -eq '✓ 导入成功' }).Count -gt 0 -and
      @($names | Where-Object { $_ -like "V$Candidate 已安装*" }).Count -gt 0
  } "显示画图成功和工具状态 $Case"
  if ((Get-FileHash -LiteralPath (Join-Path $toolDir 'usegoodai-imagines-tool.exe')).Hash -ine $manifest.files.'windows/amd64'.sha256) { throw "原生程序与候选不一致 $Case" }
  if (-not (Test-Path -LiteralPath $skillPath)) { throw "新 Skill 未安装 $Case" }
  if ((Get-FileHash -LiteralPath $authPath).Hash -ne $authHash) { throw "Codex 凭据被改写 $Case" }
  if ([IO.File]::ReadAllText($keyPath).Trim() -cne 'sk-picture-test-fixture') { throw "画图凭据错误 $Case" }
  if ((Import-Count) -ne $Count) { throw "同一条链接被重复处理 $Case" }
  Save-ImportScreen $Count
  Write-Host "$Case PASS"
}

try {
  $env:USERPROFILE = $profilePath
  # Use a fresh WebView profile after the previous upgrade and restart tests.
  $env:LOCALAPPDATA = Join-Path $work 'AppData'
  $null = New-Item -ItemType Directory -Force -Path $env:LOCALAPPDATA
  $env:CODEX_HOME = $homePath
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--force-renderer-accessibility'
  $mock = Join-Path $PSScriptRoot 'windows_image_import_mock.py'
  $gateway = Start-Process -FilePath 'python' -ArgumentList @("`"$mock`"", "`"$work`"") -PassThru -WindowStyle Hidden
  Wait-For { Test-Path -LiteralPath (Join-Path $work 'ready') } '模拟服务启动'
  Start-Process -FilePath $exePath -ArgumentList $link
  Verify-Result 1 '从画图链接冷启动'

  [IO.File]::WriteAllText($hold, '')
  Start-Process -FilePath $exePath -ArgumentList $link
  Wait-For { (Import-Count) -eq 2 } '第一条连点链接正在执行'
  Start-Process -FilePath $exePath -ArgumentList $link
  Start-Sleep -Seconds 2
  Remove-Item -LiteralPath $hold
  Verify-Result 2 '导入未结束时再次点击'
  Start-Sleep -Seconds 2
  if ((Import-Count) -ne 2) { throw '连点被排进了第二次导入' }

  Start-Process -FilePath $exePath -ArgumentList $link
  Verify-Result 3 '完成后再点击'

  Start-Process -FilePath $exePath -ArgumentList 'usegoodai://import?v=2&app=codex&key=sk-unaccepted-codex-fixture'
  Wait-For {
    $names = @(Window-Names)
    $names -contains '✓ 导入成功' -and $names -contains '已接入 UseGoodAI' -and
      ([IO.File]::ReadAllText($authPath) | ConvertFrom-Json).OPENAI_API_KEY -ceq 'sk-unaccepted-codex-fixture'
  } '指定 Codex 密钥时即使校验异常也应写入本地'
  Save-ImportScreen 'codex'
  $authHash = (Get-FileHash -LiteralPath $authPath).Hash
  Start-Process -FilePath $exePath -ArgumentList $link
  Verify-Result 4 '从 Codex 切回生图'
  Start-Process -FilePath $exePath -ArgumentList 'usegoodai://import?v=1&app=claude&key=sk-unaccepted-claude-fixture'
  Wait-For {
    $names = @(Window-Names)
    $names -contains '没检测到 Claude 桌面版' -and
      @($names | Where-Object { $_ -like '没检测到 Claude 桌面版。*' }).Count -gt 0
  } '未安装 Claude 时准确说明原因'
  Save-ImportScreen 'claude'
  if ((Get-FileHash -LiteralPath $authPath).Hash -ne $authHash) { throw '拒绝的链接改写了 Codex 凭据' }
  if ([IO.File]::ReadAllText($keyPath).Trim() -cne 'sk-picture-test-fixture') { throw '切换工具改写了画图凭据' }
  if (-not (Test-Path -LiteralPath $skillPath)) { throw '首轮安装没有写入 Skill' }
  Move-Item -LiteralPath $toolDir -Destination (Join-Path $work 'removed-tool')
  Start-Process -FilePath $exePath -ArgumentList $link
  Verify-Result 5 '删掉工具目录后保留 Skill 并重新导入'
  if (-not (Test-Path -LiteralPath (Join-Path $toolDir 'install-manifest.json'))) { throw '安装记录未恢复' }
  @{cases=7; image_imports=5; switched_to=@('codex','claude'); image_preserves_codex_auth=$true; explicit_codex_import_written=$true; repaired_skill_only=$true; network='loopback mock'} |
    ConvertTo-Json | Set-Content -LiteralPath (Join-Path $work 'report.json') -Encoding UTF8
} finally {
  if ($gateway -and -not $gateway.HasExited) { Stop-Process -Id $gateway.Id -Force }
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exePath } |
    Stop-Process -Force -ErrorAction SilentlyContinue
  $env:USERPROFILE = $originalProfile
  $env:LOCALAPPDATA = $originalLocal
  $env:CODEX_HOME = $originalHome
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $originalArguments
}
