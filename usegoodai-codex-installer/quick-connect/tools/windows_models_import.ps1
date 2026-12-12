param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class ModelWindowInput {
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(int flags, int x, int y, int data, UIntPtr extra);
}
'@

$exePath = (Resolve-Path -LiteralPath $Exe).Path
$source = Join-Path $PSScriptRoot '../../install/codex-models.ps1'
$work = Join-Path $env:RUNNER_TEMP 'models-import-window'
$originalProfile = $env:USERPROFILE
$profilePath = Join-Path $work '用户 目录'
$homePath = Join-Path $profilePath '.codex'
New-Item -ItemType Directory -Force $homePath | Out-Null
$originalHome = $env:CODEX_HOME
$originalArguments = $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
$auth = '{"OPENAI_API_KEY":"sk-models-test-fixture"}'
$config = "model = `"gpt-6.1-sol`"`r`napproval_policy = `"never`"`r`n"
[IO.File]::WriteAllText((Join-Path $homePath 'config.toml'), $config)
[IO.File]::WriteAllText((Join-Path $homePath 'auth.json'), $auth)
$process = $null
$launched = $null

. "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $work -Library
function Find-Text([string]$Text) {
  $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    Where-Object { ([string]$_.Current.Name).Trim() -ceq $Text } | Select-Object -First 1
}
function Wait-Text([string]$Text, [int]$Seconds = 25) {
  $deadline = (Get-Date).AddSeconds($Seconds)
  do {
    $element = Find-Text $Text
    if ($null -ne $element) { return $element }
    Start-Sleep -Milliseconds 200
  } until ((Get-Date) -gt $deadline)
  throw "窗口没有显示：$Text"
}

function Click-Text([string]$Text, [string]$Next) {
  foreach ($inputMethod in @('Pointer')) {
    $button = Wait-Text $Text
    Assert-VisibleTarget $process.MainWindowHandle 'models-click'
    switch ($inputMethod) {
      'Invoke' {
        try { $button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch {}
      }
      'Keyboard' {
        try {
          $button.SetFocus()
          [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
        } catch {}
      }
      'Pointer' {
        Click-Visible $button $process.MainWindowHandle
      }
    }
    for ($attempt = 0; $attempt -lt 100; $attempt++) {
      if (($Next -and (Find-Text $Next)) -or (-not $Next -and -not (Find-Text $Text))) {
        Write-Host "$inputMethod 操作窗口按钮：$Text"
        return
      }
      Start-Sleep -Milliseconds 100
    }
  }
  $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    ForEach-Object { $_.Current.Name } | Set-Content -LiteralPath (Join-Path $work 'failed-ui-names.txt') -Encoding UTF8
  throw "窗口未响应操作：$Text"
}

try {
  $env:USERPROFILE = $profilePath
  $env:CODEX_HOME = $homePath
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--force-renderer-accessibility'
  $launched = Start-Process -FilePath $exePath -PassThru
  $deadline = (Get-Date).AddSeconds(90)
  # The launcher can briefly own a console before the WebView is ready.
  # Resolve the interactive window again before taking any action.
  $window = $null
  do {
    Start-Sleep -Milliseconds 250
    $process = Get-Process -ErrorAction SilentlyContinue |
      Where-Object { $_.Path -ieq $exePath -and $_.MainWindowHandle -ne [IntPtr]::Zero -and
          $_.MainWindowTitle -ceq 'UseGoodAI中转快速接入助手' } | Select-Object -First 1
    if ($process) {
      try {
        $candidate = [System.Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
        if ($candidate.Current.ClassName -eq 'wailsWindow') { $window = $candidate }
      } catch [System.Windows.Automation.ElementNotAvailableException] { continue }
    }
  } until ($window -or (Get-Date) -gt $deadline)
  if (!$window) { Capture 'models-start-failed'; throw '助手窗口没有启动' }
  Dismiss-QuickPicker $process.MainWindowHandle 'models'
  Click-Text '国产模型' '返回 Codex 接入'
  Click-Text '导入国产模型' '确认导入（会关闭 Codex）'
  Click-Text '确认导入（会关闭 Codex）'

  $catalogPath = Join-Path $homePath 'usegoodai-models.json'
  $manifestPath = Join-Path $homePath 'usegoodai-models.managed.json'
  $deadline = (Get-Date).AddSeconds(90)
  while ((-not (Test-Path -LiteralPath $manifestPath)) -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 250
  }
  $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
  if (@($manifest).Count -ne 10) { throw '助手窗口没有完成 10 个国产模型的导入' }
  $catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($id in @('gpt-6.2-sol','gpt-6.2-astra','gpt-6.3-astra') + $manifest) {
    if (@($catalog.models | Where-Object { $_.slug -ceq $id -and $_.visibility -ceq 'list' }).Count -ne 1) {
      throw "导入后缺少或重复 $id"
    }
  }
  # The manifest is committed before config.toml. Check the complete file
  # transaction before validating preserved settings.
  $deadline = (Get-Date).AddSeconds(30)
  do {
    $committedConfig = [IO.File]::ReadAllText((Join-Path $homePath 'config.toml'))
    if ($committedConfig.Contains('model_catalog_json')) { break }
    Start-Sleep -Milliseconds 200
  } until ((Get-Date) -gt $deadline)
  $afterConfig = [IO.File]::ReadAllText((Join-Path $homePath 'config.toml'))
  if (-not $afterConfig.Contains('"persistent"')) { throw '缺少 persistent 桌面档位' }
  if (-not $afterConfig.Contains('model = "gpt-6.1-sol"') -or
      -not $afterConfig.Contains('approval_policy = "never"') -or -not $afterConfig.Contains('usegoodai-models.json')) {
    throw '导入未启用目录，或原设置发生变化'
  }
  if ([IO.File]::ReadAllText((Join-Path $homePath 'auth.json')) -cne $auth -or
      (Test-Path -LiteralPath (Join-Path $homePath 'models_cache.json'))) { throw '原凭据或缓存发生变化' }
  $unpacked = Join-Path $env:LOCALAPPDATA 'UseGoodAI/QuickConnect/models-tool/codex-models.ps1'
  if ((Get-FileHash -LiteralPath $unpacked).Hash -ne (Get-FileHash -LiteralPath $source).Hash) { throw 'EXE 解出的脚本与上层源码不一致' }
  # The files are ready before the import process has finished. Wait for
  # the Codex tab, then verify the same workflow in the already-imported UI.
  [void](Wait-Text '一键中文化')
  Start-Sleep -Milliseconds 500
  Assert-VisibleTarget $process.MainWindowHandle 'import-result'
  Capture 'import-result'
  $firstHash = (Get-FileHash -LiteralPath $catalogPath).Hash
  Click-Text '国产模型' '重新导入国产模型'
  [void](Wait-Text '已导入 10 个国产模型')
  Start-Sleep -Milliseconds 500
  Assert-VisibleTarget $process.MainWindowHandle 'reimport'
  Capture 'reimport'
  Click-Text '重新导入国产模型' '确认导入（会关闭 Codex）'
  Click-Text '确认导入（会关闭 Codex）'
  [void](Wait-Text '一键中文化' 90)
  if ((Get-FileHash -LiteralPath $catalogPath).Hash -cne $firstHash -or
      [IO.File]::ReadAllText((Join-Path $homePath 'config.toml')) -cne $afterConfig -or
      [IO.File]::ReadAllText((Join-Path $homePath 'auth.json')) -cne $auth) {
    throw '重复导入改变了模型目录、配置或凭据'
  }
  @{
    version = (Get-Item -LiteralPath $exePath).VersionInfo.ProductVersion
    system = [Environment]::OSVersion.VersionString
    embedded_script_sha256 = (Get-FileHash -LiteralPath $unpacked).Hash
    count = @($manifest).Count
    result = '原生窗口首次导入和重新导入，执行内置脚本并写入 10 个国产模型、两个 GPT-6.2、GPT-6.3 Astra 和 persistent，原默认模型和 Key 保留'
  } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $work 'report.json') -Encoding UTF8
} finally {
  Copy-Item -LiteralPath (Join-Path $homePath 'config.toml') -Destination (Join-Path $work 'observed-config.toml') -Force -ErrorAction SilentlyContinue
  if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force }
  if ($launched -and -not $launched.HasExited) { Stop-Process -Id $launched.Id -Force }
  $env:USERPROFILE = $originalProfile
  $env:CODEX_HOME = $originalHome
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $originalArguments
}
