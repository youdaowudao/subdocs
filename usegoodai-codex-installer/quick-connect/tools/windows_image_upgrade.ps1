# 原生助手窗口升级：真实点击按钮并核对实际文件；不使用真实 Key 或付费接口。
param([Parameter(Mandatory=$true)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
$Repo = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$Work = Join-Path $env:RUNNER_TEMP 'image-upgrade-window'
New-Item -ItemType Directory -Force $Work | Out-Null
$Manifest = Get-Content -LiteralPath (Join-Path $Repo 'docs/public/install/usegoodai-imagines-tool/latest.json') -Raw | ConvertFrom-Json
$Candidate = $Manifest.version
$Previous = Join-Path $Repo 'docs/public/install/usegoodai-imagines-tool/releases/v0.10.11/usegoodai-imagines-tool-v0.10.11-windows-amd64.exe'
$OriginalHome = $env:CODEX_HOME
$OriginalProfile = $env:USERPROFILE
$OriginalBrowserArguments = $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = '--force-renderer-accessibility'
$ImageExe = (Resolve-Path $Exe).Path
$Results = @()

. "$PSScriptRoot/windows_desktop_ready.ps1" -Evidence $Work -Library
function Find-Text($Root, [string]$Text) {
  $Root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    Where-Object { ([string]$_.Current.Name).Trim() -ceq $Text } | Select-Object -First 1
}
function Wait-Text($Root, [string]$Text) {
  $deadline = (Get-Date).AddSeconds(45)
  while ((Get-Date) -lt $deadline) {
    $element = Find-Text $Root $Text
    if ($null -ne $element) { return $element }
    Start-Sleep -Milliseconds 250
  }
  Screen 'failed'
  $Root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    ForEach-Object { $_.Current.Name } | Set-Content -LiteralPath (Join-Path $Work 'failed-ui-names.txt') -Encoding UTF8
  throw "窗口未显示：$Text"
}
function Click($Element) {
  $h=$process.MainWindowHandle; Assert-VisibleTarget $h 'image-click'; Click-Visible $Element $h
  Write-Host "普通鼠标点击实际窗口按钮：$($Element.Current.Name)"
}
function Screen([string]$Name) {
  if($Name -ne 'failed'){Assert-VisibleTarget $process.MainWindowHandle $Name}
  Start-Sleep -Milliseconds 350
  $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bitmap = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  try {
    $graphics.CopyFromScreen($bounds.Location,[System.Drawing.Point]::Empty,$bounds.Size)
    $bitmap.Save((Join-Path $Work "$Name.png"))
  } finally { $graphics.Dispose(); $bitmap.Dispose() }
}

try {
  foreach ($KeyState in @('saved','missing')) {
    $env:USERPROFILE = Join-Path $Work "中文 空格 $KeyState"
    $env:CODEX_HOME = Join-Path $env:USERPROFILE '.codex'
    New-Item -ItemType Directory -Force $env:CODEX_HOME | Out-Null
    'synthetic-image-key' | & $Previous install --key-stdin | Out-Null
    if ($LASTEXITCODE -ne 0) { throw '旧版本安装失败' }
    $Tool = Join-Path $env:CODEX_HOME 'tools/usegoodai-imagines-tool'
    $KeyPath = Join-Path $Tool 'api-key'
    if ($KeyState -eq 'missing') { Remove-Item -LiteralPath $KeyPath }
    $Before = if (Test-Path -LiteralPath $KeyPath) { [IO.File]::ReadAllText($KeyPath) } else { $null }
    $launched = Start-Process -FilePath $ImageExe -PassThru
    # 1.1.14 起双击的是启动守护，窗口在它启动的窗口进程里：按程序路径和窗口找。
    $process = $null
    try {
      $deadline = (Get-Date).AddSeconds(90)
      do {
        Start-Sleep -Milliseconds 250
        $process = Get-Process -ErrorAction SilentlyContinue |
          Where-Object { $_.Path -ieq $ImageExe -and $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
        $launched.Refresh()
        if (-not $process -and $launched.HasExited -and $launched.ExitCode -ne 0) { throw '助手未打开窗口就退出' }
      } until ($process -or (Get-Date) -gt $deadline)
      if (-not $process) { throw '助手窗口超时' }
      $window = [System.Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
      Dismiss-QuickPicker $process.MainWindowHandle "image-$KeyState"
      Wait-Text $window '一键接入' | Out-Null
      Wait-Text $window '网站密钥页 ↗' | Out-Null
      Wait-Text $window '国产模型' | Out-Null
      Screen "codex-$KeyState"
      Click (Wait-Text $window '生图工具')
      $title = "V0.10.11 已安装，可更新到 V$Candidate"
      if ($KeyState -eq 'missing') { $title += '，尚未配置 Key' }
      Wait-Text $window $title | Out-Null
      Screen "before-$KeyState"
      Click (Wait-Text $window "一键更新到 V$Candidate")
      $deadline = (Get-Date).AddSeconds(45)
      do {
        Start-Sleep -Milliseconds 250
        $version = (Get-Content -LiteralPath (Join-Path $Tool 'install-manifest.json') -Raw | ConvertFrom-Json).version
      } until ($version -eq $Candidate -or (Get-Date) -gt $deadline)
      if ($version -ne $Candidate) { throw '点击更新后实际安装版本未更新' }
      # The native manifest can be visible before the installer finishes
      # verifying writes and removing empty old Skill directories. The GUI's
      # completed status is emitted only after the native process exits.
      $finished = "V$Candidate 已安装"; if ($KeyState -eq 'missing') {$finished += '，缺少 Key'}
      Wait-Text $window $finished | Out-Null
      $installedExe = Join-Path $Tool 'usegoodai-imagines-tool.exe'
      if ((Get-FileHash -LiteralPath $installedExe).Hash -ine $Manifest.files.'windows/amd64'.sha256) { throw '更新后的原生程序与候选不一致' }
      $skill = Join-Path $env:CODEX_HOME 'skills/usegoodai-image-video'
      foreach ($file in @('SKILL.md','references/images.md','references/speech.md')) {
        if (-not (Test-Path -LiteralPath (Join-Path $skill $file))) { throw "更新后缺少 $file" }
      }
      if (Test-Path -LiteralPath (Join-Path $env:CODEX_HOME 'skills/usegoodai-image-generation')) { throw '旧官方 Skill 未迁移' }
      $After = if (Test-Path -LiteralPath $KeyPath) { [IO.File]::ReadAllText($KeyPath) } else { $null }
      if ($Before -cne $After) { throw '升级修改或新增了密钥' }
      Screen "after-$KeyState"
      $Results += @{ key=$KeyState; old_version_display='passed'; clicked_upgrade_button='passed'; actual_version=$version; key_preserved='passed' }
    } finally {
      if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force }
      $launched.Refresh()
      if (-not $launched.HasExited) { Stop-Process -Id $launched.Id -Force }
      Start-Sleep -Seconds 2
    }
  }
  @{ version='1.0.0'; candidate=$Candidate; scope='实际 Windows 助手窗口及内置程序；临时假 Key，无真实鉴权'; results=$Results } |
    ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $Work 'report.json') -Encoding UTF8
} finally {
  $env:USERPROFILE = $OriginalProfile
  $env:CODEX_HOME = $OriginalHome
  $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $OriginalBrowserArguments
}
